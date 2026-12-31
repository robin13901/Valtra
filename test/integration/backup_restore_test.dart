import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:valtra/database/app_database.dart';
import 'package:valtra/providers/backup_restore_provider.dart';
import 'package:valtra/services/backup_restore_service.dart';

import '../helpers/backup_test_utils.dart';

/// End-to-end backup round trip on real Drift databases:
/// export (VACUUM INTO + share) → pick & stage → next launch swap → reopen.
void main() {
  late Directory rootDirectory;
  late Directory databaseDirectory;
  late Directory temporaryDirectory;
  late BackupRestoreService service;

  setUp(() async {
    rootDirectory = await Directory.systemTemp.createTemp('valtra_backup_it_');
    databaseDirectory = Directory(p.join(rootDirectory.path, 'documents'))
      ..createSync();
    temporaryDirectory = Directory(p.join(rootDirectory.path, 'tmp'))
      ..createSync();
    service = BackupRestoreService(
      getDbDirectory: () async => databaseDirectory,
      getTempDirectory: () async => temporaryDirectory,
    );
  });

  tearDown(() async {
    await rootDirectory.delete(recursive: true);
  });

  File liveDatabaseFile() =>
      File(p.join(databaseDirectory.path, BackupRestoreService.dbFileName));

  Future<AppDatabase> openLiveDatabase() async =>
      AppDatabase(NativeDatabase(liveDatabaseFile()));

  Future<void> seed(AppDatabase database, String householdName,
      double readingValue) async {
    final householdId = await database.householdDao.insert(
      HouseholdsCompanion.insert(name: householdName, personCount: 1),
    );
    await database.electricityDao.insertReading(
      ElectricityReadingsCompanion.insert(
        householdId: householdId,
        timestamp: DateTime(2025, 1, 1),
        valueKwh: readingValue,
      ),
    );
  }

  test('a shared backup restores all data after the next launch', () async {
    // 1. Live database with "Original" data → export via share sheet.
    var database = await openLiveDatabase();
    await seed(database, 'Original', 1000);
    final filePlatform = FakeFilePlatform();
    final provider =
        BackupRestoreProvider(service: service, filePlatform: filePlatform);

    expect(await provider.exportDatabase(database), isTrue);
    final sharedBackup = File(filePlatform.sharedPaths.single);
    expect(sharedBackup.existsSync(), isTrue);

    // 2. The user keeps working: data changes after the backup.
    final households = await database.householdDao.getAllHouseholds();
    await database.householdDao.deleteHousehold(households.single.id);
    await seed(database, 'Changed later', 5);

    // 3. Restore: pick the shared file, confirm → staged, live DB untouched.
    filePlatform.pickedPath = sharedBackup.path;
    final outcome =
        await provider.restoreFromPickedFile(confirmReplace: () async => true);
    expect(outcome, RestoreOutcome.staged);
    expect(
      (await database.householdDao.getAllHouseholds()).single.name,
      'Changed later',
    );
    await database.close();
    provider.dispose();

    // 4. Next launch: swap before opening, then the backup content is live.
    expect(await applyPendingRestoreIfAny(databaseDirectory), isTrue);
    database = await openLiveDatabase();
    final restored = await database.householdDao.getAllHouseholds();
    expect(restored.map((household) => household.name), ['Original']);
    final readings =
        await database.electricityDao.getReadingsForHousehold(restored.single.id);
    expect(readings.single.valueKwh, 1000);
    await database.close();

    // The pre-restore database is kept as a safety copy.
    expect(
      File(p.join(databaseDirectory.path,
              BackupRestoreService.preRestoreBackupFileName))
          .existsSync(),
      isTrue,
    );
  });

  test('an invalid file is rejected and nothing is staged', () async {
    final invalid = File(p.join(temporaryDirectory.path, 'photo.jpg'))
      ..writeAsBytesSync(List<int>.filled(64, 7));
    final provider = BackupRestoreProvider(
      service: service,
      filePlatform: FakeFilePlatform(pickedPath: invalid.path),
    );

    final outcome =
        await provider.restoreFromPickedFile(confirmReplace: () async => true);

    expect(outcome, RestoreOutcome.invalidFile);
    expect(await service.hasPendingRestore(), isFalse);
    expect(await applyPendingRestoreIfAny(databaseDirectory), isFalse);
    provider.dispose();
  });
}
