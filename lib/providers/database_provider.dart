import 'package:flutter/foundation.dart';

import '../database/app_database.dart';

/// Singleton provider that holds the active [AppDatabase] instance.
///
/// A restored backup is swapped in at the next launch (see
/// `applyPendingRestoreIfAny`), so the instance never changes at runtime.
class DatabaseProvider extends ChangeNotifier {
  static DatabaseProvider _instance = DatabaseProvider._internal();
  DatabaseProvider._internal();

  /// Test-only constructor — creates a fresh instance for isolated tests.
  @visibleForTesting
  DatabaseProvider.forTest();

  late AppDatabase _db;

  /// The current database instance.
  AppDatabase get db => _db;

  @visibleForTesting
  static set instance(DatabaseProvider provider) => _instance = provider;

  static DatabaseProvider get instance => _instance;

  /// Called once at app start to set the initial database.
  void initialize(AppDatabase db) {
    _db = db;
    notifyListeners();
  }
}
