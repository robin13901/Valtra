import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Seam for OS file operations used by backup / restore: export via the OS
/// share sheet and import via the document picker.
///
/// Widget and provider tests inject a fake so they never touch a platform
/// channel; production uses [SystemFilePlatform].
abstract interface class FilePlatform {
  /// Opens the OS document picker. Returns the picked path or null.
  ///
  /// Unfiltered on purpose: the iOS picker greys out extensions without a
  /// declared UTI, and the picked file is validated anyway.
  Future<String?> pickBackupFile();

  /// Hands [path] to the OS share sheet (iOS UIActivityViewController /
  /// Android ACTION_SEND). Returns true if the sheet reported success.
  Future<bool> shareFile(String path, {String? subject});
}

/// Production [FilePlatform] backed by `file_picker` and `share_plus`.
class SystemFilePlatform implements FilePlatform {
  const SystemFilePlatform();

  @override
  Future<String?> pickBackupFile() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    return result?.files.singleOrNull?.path;
  }

  @override
  Future<bool> shareFile(String path, {String? subject}) async {
    final result = await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], subject: subject),
    );
    return result.status == ShareResultStatus.success;
  }
}
