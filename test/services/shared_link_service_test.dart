import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/services/app_launcher.dart';
import 'package:media_saver/services/shared_link_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('extractInstagramLink', () {
    test('plain link', () {
      expect(extractInstagramLink('https://www.instagram.com/reel/C9abCd12/?igsh=MWQ1'),
          'https://www.instagram.com/reel/C9abCd12/?igsh=MWQ1');
    });

    test('link inside Instagram share text with a caption', () {
      const text = 'Check out this reel by @natgeo 🌍\n'
          'https://www.instagram.com/reel/DYK5yTbkVyJ/?igsh=abc123';
      expect(extractInstagramLink(text), 'https://www.instagram.com/reel/DYK5yTbkVyJ/?igsh=abc123');
    });

    test('ignores trailing punctuation from the sentence', () {
      expect(extractInstagramLink('Look (https://instagram.com/p/C9abCd12/).'),
          'https://instagram.com/p/C9abCd12/');
      expect(extractInstagramLink('"www.instagram.com/reel/C9abCd12/"!'),
          'www.instagram.com/reel/C9abCd12/');
    });

    test('skips non-post Instagram links and picks the first post link', () {
      const text = 'Follow https://www.instagram.com/natgeo/ and watch '
          'https://www.instagram.com/p/AAAAA11/ then https://www.instagram.com/p/BBBBB22/';
      expect(extractInstagramLink(text), 'https://www.instagram.com/p/AAAAA11/');
    });

    test('share links and case-insensitive hosts', () {
      expect(extractInstagramLink('HTTPS://WWW.INSTAGRAM.COM/share/BAhG3xYzQ1/'),
          'HTTPS://WWW.INSTAGRAM.COM/share/BAhG3xYzQ1/');
    });

    test('no Instagram post link', () {
      expect(extractInstagramLink('https://youtube.com/watch?v=x'), isNull);
      expect(extractInstagramLink('hello'), isNull);
      expect(extractInstagramLink(''), isNull);
    });
  });

  group('PlatformSharedLinkService (Android share intent)', () {
    const channel = MethodChannel('com.starkin.media_saver/share');
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('returns the link the app was launched with', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getInitialText');
        return 'Watch this https://www.instagram.com/reel/C9abCd12/?igsh=x';
      });
      expect(await PlatformSharedLinkService(channel: channel).initialLink(),
          'https://www.instagram.com/reel/C9abCd12/?igsh=x');
    });

    test('ignores launch text without an Instagram link', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => 'just some text');
      expect(await PlatformSharedLinkService(channel: channel).initialLink(), isNull);
    });

    test('no share handler (iOS) means no link, not a crash', () async {
      expect(await PlatformSharedLinkService(channel: channel).initialLink(), isNull);
    });

    test('links shared while running are streamed', () async {
      final service = PlatformSharedLinkService(channel: channel);
      final received = <String>[];
      final sub = service.links.listen(received.add);

      Future<void> nativeSends(String text) => messenger.handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall('onSharedText', text)),
            (_) {},
          );
      await nativeSends('https://www.instagram.com/p/AAAAA11/');
      await nativeSends('not a link');
      await nativeSends('reel https://instagram.com/reel/BBBBB22/');
      await Future<void>.delayed(Duration.zero);

      expect(received, ['https://www.instagram.com/p/AAAAA11/', 'https://instagram.com/reel/BBBBB22/']);
      await sub.cancel();
    });
  });

  group('PlatformAppLauncher', () {
    const channel = MethodChannel('com.starkin.media_saver/apps');
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('opens WhatsApp, falling back to WhatsApp Business', () async {
      final tried = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        final package = (call.arguments as Map)['package'] as String;
        tried.add(package);
        return package == 'com.whatsapp.w4b';
      });
      expect(await const PlatformAppLauncher(channel: channel).openWhatsApp(), isTrue);
      expect(tried, ['com.whatsapp', 'com.whatsapp.w4b']);
    });

    test('reports false when neither app is installed', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => false);
      expect(await const PlatformAppLauncher(channel: channel).openWhatsApp(), isFalse);
    });

    test('reports false without the native side', () async {
      expect(await const PlatformAppLauncher(channel: channel).openWhatsApp(), isFalse);
    });
  });
}
