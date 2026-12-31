import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:valtra/database/app_database.dart';
import 'package:valtra/providers/backup_restore_provider.dart';
import 'package:valtra/services/backup_restore_service.dart';

import '../helpers/backup_test_utils.dart';

class MockBackupRestoreService extends Mock implements BackupRestoreService {}

void main() {
  late MockBackupRestoreService service;
  late FakeFilePlatform filePlatform;
  late BackupRestoreProvider provider;
  late AppDatabase database;
  final backupFile = File('backup.valtra');

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    registerFallbackValue(File('fallback'));
    registerFallbackValue(AppDatabase(NativeDatabase.memory()));
  });

  setUp(() {
    service = MockBackupRestoreService();
    filePlatform = FakeFilePlatform();
    provider =
        BackupRestoreProvider(service: service, filePlatform: filePlatform);
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    provider.dispose();
    await database.close();
  });

  List<BackupRestoreState> recordStates() {
    final states = <BackupRestoreState>[];
    provider.addListener(() => states.add(provider.state));
    return states;
  }

  test('starts idle and not loading', () {
    expect(provider.state, BackupRestoreState.idle);
    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNull);
  });

  test('defaults to the system file platform', () {
    expect(() => BackupRestoreProvider(service: service), returnsNormally);
  });

  group('exportDatabase', () {
    test('creates a backup and hands it to the share sheet', () async {
      when(() => service.createBackup(any()))
          .thenAnswer((_) async => backupFile);
      final states = recordStates();

      final exported = await provider.exportDatabase(database);

      expect(exported, isTrue);
      expect(states, [BackupRestoreState.exporting, BackupRestoreState.success]);
      expect(filePlatform.sharedPaths, [backupFile.path]);
      expect(filePlatform.sharedSubjects, ['Valtra Backup']);
    });

    test('reports loading while exporting', () async {
      when(() => service.createBackup(any())).thenAnswer((_) async {
        expect(provider.isLoading, isTrue);
        return backupFile;
      });

      await provider.exportDatabase(database);
      expect(provider.isLoading, isFalse);
    });

    test('sets error state when the backup fails', () async {
      when(() => service.createBackup(any()))
          .thenThrow(const FileSystemException('disk full'));

      final exported = await provider.exportDatabase(database);

      expect(exported, isFalse);
      expect(provider.state, BackupRestoreState.error);
      expect(provider.errorMessage, contains('disk full'));
      expect(filePlatform.sharedPaths, isEmpty);
    });

    test('sets error state when sharing fails', () async {
      when(() => service.createBackup(any()))
          .thenAnswer((_) async => backupFile);
      filePlatform.shareError = Exception('no share target');

      expect(await provider.exportDatabase(database), isFalse);
      expect(provider.state, BackupRestoreState.error);
    });
  });

  group('restoreFromPickedFile', () {
    test('returns cancelled when the picker is dismissed', () async {
      var confirmAsked = false;

      final outcome = await provider.restoreFromPickedFile(
        confirmReplace: () async => confirmAsked = true,
      );

      expect(outcome, RestoreOutcome.cancelled);
      expect(confirmAsked, isFalse);
      verifyNever(() => service.stageRestore(any()));
    });

    test('returns cancelled when the user declines the confirmation',
        () async {
      filePlatform.pickedPath = backupFile.path;

      final outcome =
          await provider.restoreFromPickedFile(confirmReplace: () async => false);

      expect(outcome, RestoreOutcome.cancelled);
      verifyNever(() => service.stageRestore(any()));
    });

    test('stages the picked file after confirmation', () async {
      filePlatform.pickedPath = backupFile.path;
      when(() => service.stageRestore(any())).thenAnswer((_) async => true);
      final states = recordStates();

      final outcome =
          await provider.restoreFromPickedFile(confirmReplace: () async => true);

      expect(outcome, RestoreOutcome.staged);
      expect(states,
          [BackupRestoreState.validating, BackupRestoreState.success]);
      final stagedFile =
          verify(() => service.stageRestore(captureAny())).captured.single
              as File;
      expect(stagedFile.path, backupFile.path);
    });
  });

  group('stageRestore', () {
    test('returns invalidFile for files the service rejects', () async {
      when(() => service.stageRestore(any())).thenAnswer((_) async => false);

      final outcome = await provider.stageRestore(backupFile);

      expect(outcome, RestoreOutcome.invalidFile);
      expect(provider.state, BackupRestoreState.error);
      expect(provider.errorMessage, 'Invalid backup file');
    });

    test('returns failed when staging throws', () async {
      when(() => service.stageRestore(any()))
          .thenThrow(const FileSystemException('read-only'));

      final outcome = await provider.stageRestore(backupFile);

      expect(outcome, RestoreOutcome.failed);
      expect(provider.errorMessage, contains('read-only'));
    });

    test('reports loading while validating', () async {
      when(() => service.stageRestore(any())).thenAnswer((_) async {
        expect(provider.isLoading, isTrue);
        return true;
      });

      await provider.stageRestore(backupFile);
    });
  });

  test('resetState returns to idle and clears the error', () async {
    when(() => service.stageRestore(any())).thenAnswer((_) async => false);
    await provider.stageRestore(backupFile);

    provider.resetState();

    expect(provider.state, BackupRestoreState.idle);
    expect(provider.errorMessage, isNull);
  });
}
