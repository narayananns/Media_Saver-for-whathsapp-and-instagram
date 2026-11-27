import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet for a saved file, so it can be sent in a
/// chat, posted as a WhatsApp status, shared to Instagram, etc.
abstract interface class FileSharer {
  /// Returns false when sharing failed.
  Future<bool> shareFile(String path, {String? text});
}

class SystemFileSharer implements FileSharer {
  const SystemFileSharer();

  @override
  Future<bool> shareFile(String path, {String? text}) async {
    try {
      final result = await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: text),
      );
      return result.status != ShareResultStatus.unavailable;
    } catch (_) {
      return false;
    }
  }
}
