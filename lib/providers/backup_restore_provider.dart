import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../services/backup_restore_service.dart';
import '../services/file_platform.dart';

/// State of the backup/restore operation.
enum BackupRestoreState { idle, exporting, validating, success, error }

/// Result of [BackupRestoreProvider.restoreFromPickedFile].
enum RestoreOutcome {
  /// The user dismissed the file picker.
  cancelled,

  /// The file was validated and staged; it is applied at the next launch.
  staged,

  /// The picked file is not a valid Valtra backup.
  invalidFile,

  /// Staging failed for another reason (I/O …).
  failed,
}

/// Bridges [BackupRestoreService] + [FilePlatform] to the UI.
///
/// Export creates a snapshot and opens the OS share sheet; restore picks a
/// file, validates and stages it for the next launch (Trailblazer workflow).
class BackupRestoreProvider extends ChangeNotifier {
  final BackupRestoreService _service;
  final FilePlatform _filePlatform;

  BackupRestoreState _state = BackupRestoreState.idle;
  String? _errorMessage;

  BackupRestoreProvider({
    required BackupRestoreService service,
    FilePlatform filePlatform = const SystemFilePlatform(),
  })  : _service = service,
        _filePlatform = filePlatform;

  /// Current operation state.
  BackupRestoreState get state => _state;

  /// Error message from the last failed operation, if any.
  String? get errorMessage => _errorMessage;

  /// Whether an export or restore is currently in progress.
  bool get isLoading =>
      _state == BackupRestoreState.exporting ||
      _state == BackupRestoreState.validating;

  void _setState(BackupRestoreState state, {String? errorMessage}) {
    _state = state;
    _errorMessage = errorMessage;
    notifyListeners();
  }

  /// Creates a backup of [database] and opens the share sheet with it.
  ///
  /// Returns true when the backup file was created and handed to the sheet.
  Future<bool> exportDatabase(AppDatabase database) async {
    _setState(BackupRestoreState.exporting);
    try {
      final backupFile = await _service.createBackup(database);
      await _filePlatform.shareFile(backupFile.path, subject: 'Valtra Backup');
      _setState(BackupRestoreState.success);
      return true;
    } catch (error) {
      _setState(BackupRestoreState.error, errorMessage: error.toString());
      return false;
    }
  }

  /// Opens the file picker; when the user confirms via [confirmReplace], the
  /// picked file is validated and staged for the next launch.
  Future<RestoreOutcome> restoreFromPickedFile({
    required Future<bool> Function() confirmReplace,
  }) async {
    final path = await _filePlatform.pickBackupFile();
    if (path == null) return RestoreOutcome.cancelled;
    if (!await confirmReplace()) return RestoreOutcome.cancelled;
    return stageRestore(File(path));
  }

  /// Validates [file] and stages it as pending restore.
  Future<RestoreOutcome> stageRestore(File file) async {
    _setState(BackupRestoreState.validating);
    try {
      final staged = await _service.stageRestore(file);
      if (!staged) {
        _setState(BackupRestoreState.error,
            errorMessage: 'Invalid backup file');
        return RestoreOutcome.invalidFile;
      }
      _setState(BackupRestoreState.success);
      return RestoreOutcome.staged;
    } catch (error) {
      _setState(BackupRestoreState.error, errorMessage: error.toString());
      return RestoreOutcome.failed;
    }
  }

  /// Resets the provider to [BackupRestoreState.idle] and clears messages.
  void resetState() => _setState(BackupRestoreState.idle);
}
