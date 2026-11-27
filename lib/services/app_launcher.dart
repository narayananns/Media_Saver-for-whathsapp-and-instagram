import 'package:flutter/services.dart';

/// Opens other installed apps.
abstract interface class AppLauncher {
  /// Opens WhatsApp (or WhatsApp Business). Returns false if neither is
  /// installed or the platform does not support it.
  Future<bool> openWhatsApp();
}

class PlatformAppLauncher implements AppLauncher {
  const PlatformAppLauncher({
    this._channel = const MethodChannel('com.starkin.media_saver/apps'),
  });

  final MethodChannel _channel;

  static const List<String> _whatsAppPackages = ['com.whatsapp', 'com.whatsapp.w4b'];

  @override
  Future<bool> openWhatsApp() async {
    for (final package in _whatsAppPackages) {
      try {
        if (await _channel.invokeMethod<bool>('launch', {'package': package}) ?? false) {
          return true;
        }
      } on MissingPluginException {
        return false;
      } on PlatformException {
        continue;
      }
    }
    return false;
  }
}
