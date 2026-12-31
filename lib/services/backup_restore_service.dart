import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

import '../database/app_database.dart';

/// Backup / restore of the Valtra database — the Trailblazer workflow:
///
/// * **Export** — `VACUUM INTO` writes a single-file, WAL-free snapshot of the
///   live database into the temp directory; the UI hands that file to the OS
///   share sheet (save to Files, send via mail / messenger, cloud drives …).
/// * **Restore** — the picked file is validated, then *staged* next to the
///   live database. The actual swap happens at the next app launch in
///   [applyPendingRestoreIfAny], before Drift opens any connection. That
///   avoids closing the live database while every provider still holds DAOs
///   and stream subscriptions bound to it.
class BackupRestoreService {
  /// Name of the live Valtra database file.
  static const dbFileName = 'valtra.sqlite';

  /// File extension of exported backups.
  static const backupFileExtension = 'valtra';

  /// A validated backup waiting to be swapped in at the next launch.
  static const pendingRestoreFileName = 'valtra.restore-pending';

  /// Temp name while staging; renamed to [pendingRestoreFileName] only after
  /// the copy completed so a crash can never leave a truncated pending file.
  static const pendingRestoreTempFileName = 'valtra.restore-pending.tmp';

  /// Copy of the previous database kept when a restore is applied.
  static const preRestoreBackupFileName = 'valtra.pre-restore.sqlite';

  /// Highest schema version this app can open.
  static const expectedSchemaVersion = 6;

  final Future<Directory> Function() _getDbDirectory;
  final Future<Directory> Function() _getTempDirectory;
  final DateTime Function() _now;

  /// Creates a [BackupRestoreService]; the directory providers and clock can
  /// be overridden in tests.
  BackupRestoreService({
    Future<Directory> Function()? getDbDirectory,
    Future<Directory> Function()? getTempDirectory,
    DateTime Function()? now,
  })  : _getDbDirectory = getDbDirectory ?? getApplicationDocumentsDirectory,
        _getTempDirectory = getTempDirectory ?? getTemporaryDirectory,
        _now = now ?? DateTime.now;

  /// Writes a snapshot of [database] into the temp directory and returns it.
  ///
  /// File name: `valtra_backup_YYYYMMDD_HHmm.valtra`.
  Future<File> createBackup(AppDatabase database) async {
    final tempDirectory = await _getTempDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(_now());
    final destinationPath = p.join(
      tempDirectory.path,
      'valtra_backup_$stamp.$backupFileExtension',
    );
    final destination = File(destinationPath);
    if (destination.existsSync()) destination.deleteSync();
    await database.customStatement('VACUUM INTO ?', [destinationPath]);
    return destination;
  }

  /// Whether [file] is a genuine, intact Valtra database this app can open.
  ///
  /// Checks: non-empty SQLite file, `PRAGMA quick_check` ok, a `households`
  /// table and a schema version between 1 and [expectedSchemaVersion].
  Future<bool> validateBackupFile(File file) async =>
      isValidValtraDatabase(file, checkIntegrity: true);

  /// Validates [source] and stages it for the next launch.
  ///
  /// Returns `false` (and stages nothing) if [source] is not a valid backup.
  /// The live database is never touched here.
  Future<bool> stageRestore(File source) async {
    if (!await validateBackupFile(source)) return false;
    final directory = await _getDbDirectory();
    final tempFile = File(p.join(directory.path, pendingRestoreTempFileName));
    final pendingFile = File(p.join(directory.path, pendingRestoreFileName));
    if (tempFile.existsSync()) tempFile.deleteSync();
    if (pendingFile.existsSync()) pendingFile.deleteSync();
    await source.copy(tempFile.path);
    await tempFile.rename(pendingFile.path);
    return true;
  }

  /// Whether a restore is staged and waiting for the next launch.
  Future<bool> hasPendingRestore() async {
    final directory = await _getDbDirectory();
    return File(p.join(directory.path, pendingRestoreFileName)).existsSync();
  }
}

/// Swaps a staged restore into place. MUST run before the database is opened.
///
/// * A stray temp file from an interrupted staging is always discarded.
/// * A pending file that is not a valid Valtra database is discarded without
///   touching the live database.
/// * Otherwise the live database is kept as
///   [BackupRestoreService.preRestoreBackupFileName], its `-wal` / `-shm`
///   sidecars are removed and the pending file becomes the live database.
///
/// Returns `true` only when a restore was applied. Never throws.
Future<bool> applyPendingRestoreIfAny(Directory databaseDirectory) async {
  try {
    final tempFile = File(p.join(
      databaseDirectory.path,
      BackupRestoreService.pendingRestoreTempFileName,
    ));
    if (tempFile.existsSync()) tempFile.deleteSync();

    final pendingFile = File(p.join(
      databaseDirectory.path,
      BackupRestoreService.pendingRestoreFileName,
    ));
    if (!pendingFile.existsSync()) return false;

    if (!isValidValtraDatabase(pendingFile, checkIntegrity: false)) {
      pendingFile.deleteSync();
      return false;
    }

    final livePath =
        p.join(databaseDirectory.path, BackupRestoreService.dbFileName);
    final liveFile = File(livePath);
    if (liveFile.existsSync()) {
      liveFile.copySync(p.join(
        databaseDirectory.path,
        BackupRestoreService.preRestoreBackupFileName,
      ));
    }
    for (final path in [livePath, '$livePath-wal', '$livePath-shm']) {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    }
    await pendingFile.rename(livePath);
    return true;
  } on Object catch (error) {
    debugPrint('Applying pending restore failed, keeping current DB: $error');
    return false;
  }
}

/// Opens [file] read-only and checks that it is a Valtra database.
/// [checkIntegrity] additionally runs `PRAGMA quick_check`. Never throws.
@visibleForTesting
bool isValidValtraDatabase(File file, {required bool checkIntegrity}) {
  if (!file.existsSync() || file.lengthSync() == 0) return false;
  sql.Database? database;
  try {
    database = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
    if (checkIntegrity) {
      final integrityRows = database.select('PRAGMA quick_check');
      if (integrityRows.isEmpty ||
          integrityRows.first.values.first != 'ok') {
        return false;
      }
    }
    final tables = database.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='households'",
    );
    if (tables.isEmpty) return false;
    final version =
        database.select('PRAGMA user_version').first['user_version'] as int;
    return version >= 1 &&
        version <= BackupRestoreService.expectedSchemaVersion;
  } on Object {
    return false;
  } finally {
    database?.dispose();
  }
}
