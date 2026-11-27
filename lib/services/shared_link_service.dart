import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/instagram_url.dart';

/// Instagram links shared to the app from other apps' share sheets.
abstract interface class SharedLinkService {
  /// The link the app was launched with, if any (delivered once).
  Future<String?> initialLink();

  /// Links shared while the app is already running.
  Stream<String> get links;
}

/// [SharedLinkService] backed by the Android share intent (see
/// `MainActivity.kt`). On platforms without the native side it simply
/// reports nothing.
class PlatformSharedLinkService implements SharedLinkService {
  PlatformSharedLinkService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.starkin.media_saver/share') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText' && call.arguments is String) {
        final link = extractInstagramLink(call.arguments as String);
        if (link != null) _links.add(link);
      }
    });
  }

  final MethodChannel _channel;
  final StreamController<String> _links = StreamController<String>.broadcast();

  @override
  Stream<String> get links => _links.stream;

  @override
  Future<String?> initialLink() async {
    try {
      final text = await _channel.invokeMethod<String>('getInitialText');
      return text == null ? null : extractInstagramLink(text);
    } on MissingPluginException {
      return null; // iOS / tests: no share handler.
    } on PlatformException catch (e) {
      debugPrint('Reading the shared link failed: $e');
      return null;
    }
  }
}

final RegExp _urlLike = RegExp(r'(?:https?://)?(?:www\.|m\.)?instagram\.com/\S+', caseSensitive: false);

/// Finds the first supported Instagram link in free text, e.g.
/// "Check this out! https://www.instagram.com/reel/ABC123/?igsh=x".
/// Trailing punctuation from the surrounding sentence is ignored.
String? extractInstagramLink(String text) {
  for (final match in _urlLike.allMatches(text)) {
    var candidate = match[0]!;
    while (candidate.isNotEmpty && '.,;:!?)]}>"\''.contains(candidate[candidate.length - 1])) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    if (InstagramUrl.tryParse(candidate) != null) return candidate;
  }
  return null;
}
