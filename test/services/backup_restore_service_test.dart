import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:valtra/database/app_database.dart';
import 'package:valtra/services/backup_restore_service.dart';

import '../helpers/backup_test_utils.dart';

void main() {
  late Directory databaseDirectory;
  late Directory temporaryDirectory;
  late BackupRestoreService service;

  String inDatabaseDirectory(String name) =>
      p.join(databaseDirectory.path, name);

  setUp(() {
    databaseDirectory = Directory.systemTemp.createTempSync('valtra_db_');
    temporaryDirectory = Directory.systemTemp.createTempSync('valtra_tmp_');
    createFakeValtraDatabase(
        inDatabaseDirectory(BackupRestoreService.dbFileName));
    service = BackupRestoreService(
      getDbDirectory: () async => databaseDirectory,
      getTempDirectory: () async => temporaryDirectory,
      now: () => DateTime(2026, 3, 9, 14, 5),
    );
  });

  tearDown(() {
    databaseDirectory.deleteSync(recursive: true);
    temporaryDirectory.deleteSync(recursive: true);
  });

  group('createBackup', () {
    test('writes a VACUUM INTO snapshot with timestamped name', () async {
      final database = AppDatabase(NativeDatabase.memory());
      await database.householdDao.insert(
        HouseholdsCompanion.insert(name: 'Home', personCount: 2),
      );

      final backup = await service.createBackup(database);
      await database.close();

      expect(p.basename(backup.path), 'valtra_backup_20260309_1405.valtra');
      expect(p.dirname(backup.path), temporaryDirectory.path);
      expect(await service.validateBackupFile(backup), isTrue);
    });

    test('overwrites an existing backup with the same name', () async {
      final database = AppDatabase(NativeDatabase.memory());
      await database.householdDao.insert(
        HouseholdsCompanion.insert(name: 'Home', personCount: 1),
      );
      File(p.join(temporaryDirectory.path,
              'valtra_backup_20260309_1405.valtra'))
          .writeAsStringSync('stale');

      final backup = await service.createBackup(database);
      await database.close();

      expect(await service.validateBackupFile(backup), isTrue);
    });

    test('uses DateTime.now and path_provider defaults when not overridden',
        () {
      expect(BackupRestoreService.new, returnsNormally);
    });
  });

  group('validateBackupFile', () {
    test('accepts a database with households table and supported version',
        () async {
      final file = File(p.join(temporaryDirectory.path, 'valid.valtra'));
      createFakeValtraDatabase(file.path, schemaVersion: 5);

      expect(await service.validateBackupFile(file), isTrue);
    });

    test('rejects missing and empty files', () async {
      final missing = File(p.join(temporaryDirectory.path, 'missing.valtra'));
      final empty = File(p.join(temporaryDirectory.path, 'empty.valtra'))
        ..writeAsBytesSync([]);

      expect(await service.validateBackupFile(missing), isFalse);
      expect(await service.validateBackupFile(empty), isFalse);
    });

    test('rejects non-SQLite files', () async {
      final text = File(p.join(temporaryDirectory.path, 'notes.txt'))
        ..writeAsStringSync('definitely not sqlite');

      expect(await service.validateBackupFile(text), isFalse);
    });

    test('rejects databases without households table', () async {
      final file = File(p.join(temporaryDirectory.path, 'other.valtra'));
      createFakeValtraDatabase(file.path, withHouseholdsTable: false);

      expect(await service.validateBackupFile(file), isFalse);
    });

    test('rejects version 0 and versions newer than the app', () async {
      final versionZero = File(p.join(temporaryDirectory.path, 'v0.valtra'));
      createFakeValtraDatabase(versionZero.path, schemaVersion: 0);
      final tooNew = File(p.join(temporaryDirectory.path, 'v99.valtra'));
      createFakeValtraDatabase(tooNew.path, schemaVersion: 99);

      expect(await service.validateBackupFile(versionZero), isFalse);
      expect(await service.validateBackupFile(tooNew), isFalse);
    });
  });

  group('stageRestore / hasPendingRestore', () {
    test('stages a valid backup without touching the live database',
        () async {
      final liveBefore = File(
              inDatabaseDirectory(BackupRestoreService.dbFileName))
          .readAsBytesSync();
      final backup = File(p.join(temporaryDirectory.path, 'backup.valtra'));
      createFakeValtraDatabase(backup.path, schemaVersion: 4);

      expect(await service.hasPendingRestore(), isFalse);
      expect(await service.stageRestore(backup), isTrue);

      expect(await service.hasPendingRestore(), isTrue);
      expect(
        File(inDatabaseDirectory(BackupRestoreService.dbFileName))
            .readAsBytesSync(),
        liveBefore,
      );
      expect(
        File(inDatabaseDirectory(
                BackupRestoreService.pendingRestoreTempFileName))
            .existsSync(),
        isFalse,
      );
    });

    test('replaces a previously staged backup and stale temp file',
        () async {
      File(inDatabaseDirectory(BackupRestoreService.pendingRestoreFileName))
          .writeAsStringSync('old');
      File(inDatabaseDirectory(BackupRestoreService.pendingRestoreTempFileName))
          .writeAsStringSync('stale');
      final backup = File(p.join(temporaryDirectory.path, 'backup.valtra'));
      createFakeValtraDatabase(backup.path);

      expect(await service.stageRestore(backup), isTrue);
      final pending = File(
          inDatabaseDirectory(BackupRestoreService.pendingRestoreFileName));
      expect(pending.readAsBytesSync(), backup.readAsBytesSync());
    });

    test('refuses invalid files and stages nothing', () async {
      final invalid = File(p.join(temporaryDirectory.path, 'bad.valtra'))
        ..writeAsStringSync('garbage');

      expect(await service.stageRestore(invalid), isFalse);
      expect(await service.hasPendingRestore(), isFalse);
    });
  });

  group('applyPendingRestoreIfAny', () {
    test('returns false when nothing is staged and removes stray temp file',
        () async {
      final stray = File(
          inDatabaseDirectory(BackupRestoreService.pendingRestoreTempFileName))
        ..writeAsStringSync('half-copied');

      expect(await applyPendingRestoreIfAny(databaseDirectory), isFalse);
      expect(stray.existsSync(), isFalse);
    });

    test('swaps the staged file in, keeps a pre-restore copy, drops sidecars',
        () async {
      final livePath = inDatabaseDirectory(BackupRestoreService.dbFileName);
      final liveBefore = File(livePath).readAsBytesSync();
      File('$livePath-wal').writeAsStringSync('wal');
      File('$livePath-shm').writeAsStringSync('shm');
      final backup = File(p.join(temporaryDirectory.path, 'backup.valtra'));
      createFakeValtraDatabase(backup.path, schemaVersion: 3);
      await service.stageRestore(backup);

      expect(await applyPendingRestoreIfAny(databaseDirectory), isTrue);

      expect(File(livePath).readAsBytesSync(), backup.readAsBytesSync());
      expect(
        File(inDatabaseDirectory(
                BackupRestoreService.preRestoreBackupFileName))
            .readAsBytesSync(),
        liveBefore,
      );
      expect(File('$livePath-wal').existsSync(), isFalse);
      expect(File('$livePath-shm').existsSync(), isFalse);
      expect(await service.hasPendingRestore(), isFalse);
    });

    test('works when no live database exists yet', () async {
      File(inDatabaseDirectory(BackupRestoreService.dbFileName)).deleteSync();
      final backup = File(p.join(temporaryDirectory.path, 'backup.valtra'));
      createFakeValtraDatabase(backup.path);
      await service.stageRestore(backup);

      expect(await applyPendingRestoreIfAny(databaseDirectory), isTrue);
      expect(
        File(inDatabaseDirectory(
                BackupRestoreService.preRestoreBackupFileName))
            .existsSync(),
        isFalse,
      );
    });

    test('discards an implausible pending file and keeps the live database',
        () async {
      final livePath = inDatabaseDirectory(BackupRestoreService.dbFileName);
      final liveBefore = File(livePath).readAsBytesSync();
      final pending = File(
          inDatabaseDirectory(BackupRestoreService.pendingRestoreFileName))
        ..writeAsStringSync('corrupt');

      expect(await applyPendingRestoreIfAny(databaseDirectory), isFalse);
      expect(pending.existsSync(), isFalse);
      expect(File(livePath).readAsBytesSync(), liveBefore);
    });

    test('never throws, even for a missing directory', () async {
      final missing =
          Directory(p.join(temporaryDirectory.path, 'does', 'not', 'exist'));
      expect(await applyPendingRestoreIfAny(missing), isFalse);
    });
  });

  group('isValidValtraDatabase', () {
    test('integrity check can be skipped', () {
      final file = File(p.join(temporaryDirectory.path, 'quick.valtra'));
      createFakeValtraDatabase(file.path);
      expect(isValidValtraDatabase(file, checkIntegrity: false), isTrue);
      expect(isValidValtraDatabase(file, checkIntegrity: true), isTrue);
    });
  });
}
