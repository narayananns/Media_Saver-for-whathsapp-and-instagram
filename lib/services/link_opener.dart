import 'package:url_launcher/url_launcher.dart';

/// Opens a web link outside the app. Instagram links open in the Instagram
/// app when it is installed (Android App Links / iOS Universal Links), and
/// in the browser otherwise.
abstract interface class LinkOpener {
  /// Returns false when no app could handle [uri].
  Future<bool> open(Uri uri);
}

class ExternalLinkOpener implements LinkOpener {
  const ExternalLinkOpener();

  @override
  Future<bool> open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
