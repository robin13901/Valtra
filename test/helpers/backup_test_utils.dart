import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:valtra/services/file_platform.dart';

/// Writes a minimal SQLite file that looks like a Valtra database:
/// a `households` table and `PRAGMA user_version = schemaVersion`.
void createFakeValtraDatabase(
  String path, {
  int schemaVersion = 6,
  bool withHouseholdsTable = true,
}) {
  final database = sql.sqlite3.open(path);
  if (withHouseholdsTable) {
    database.execute(
      'CREATE TABLE households (id INTEGER PRIMARY KEY, name TEXT NOT NULL)',
    );
  } else {
    database.execute('CREATE TABLE other (id INTEGER PRIMARY KEY)');
  }
  database.execute('PRAGMA user_version = $schemaVersion');
  database.dispose();
}

/// In-memory [FilePlatform] for tests: returns [pickedPath] from the picker
/// and records every shared file.
class FakeFilePlatform implements FilePlatform {
  FakeFilePlatform({this.pickedPath, this.shareError});

  /// Path returned by [pickBackupFile]; null simulates a cancelled picker.
  String? pickedPath;

  /// Thrown by [shareFile] when non-null.
  Object? shareError;

  final List<String> sharedPaths = [];
  final List<String?> sharedSubjects = [];
  int pickCount = 0;

  @override
  Future<String?> pickBackupFile() async {
    pickCount++;
    return pickedPath;
  }

  @override
  Future<bool> shareFile(String path, {String? subject}) async {
    if (shareError != null) throw shareError!;
    sharedPaths.add(path);
    sharedSubjects.add(subject);
    return true;
  }
}
