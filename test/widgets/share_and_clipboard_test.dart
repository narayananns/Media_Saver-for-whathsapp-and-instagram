import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/services/whatsapp/storage_permission.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/whatsapp/status_access_guide.dart';
import 'package:media_saver/ui/whatsapp/whatsapp_tab.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

final _field = find.byKey(InstagramDownloadCard.urlFieldKey);
final _banner = find.byKey(ClipboardLinkBanner.bannerKey);

String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(find.descendant(of: _field, matching: find.byType(TextField))).controller!.text;

/// Puts [text] on the (mocked) system clipboard; returns a counter of reads.
ValueNotifier<int> _mockClipboard(WidgetTester tester, String? text) {
  final reads = ValueNotifier(0);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    switch (call.method) {
      case 'Clipboard.hasStrings':
        return {'value': text != null && text.isNotEmpty};
      case 'Clipboard.getData':
        reads.value++;
        return text == null ? null : {'text': text};
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
  return reads;
}

Future<void> _resumeApp(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

void main() {
  group('share to Media Saver from Instagram', () {
    testWidgets('opening the app from the share sheet starts the download', (tester) async {
      final services = TestServices(
        sharedLinks: FakeSharedLinkService(
          launchLink: 'https://www.instagram.com/reel/C9abCd12/?igsh=x',
        ),
      );
      await tester.pumpApp(services);

      expect(services.extractor.calls.single.shortcode, 'C9abCd12');
      expect(_fieldText(tester), 'https://www.instagram.com/reel/C9abCd12/?igsh=x');
      expect(find.byKey(InstagramDownloadCard.resultKey), findsOneWidget);
    });

    testWidgets('sharing while the app is open on WhatsApp switches to Instagram',
        (tester) async {
      final services = TestServices();
      await tester.pumpApp(services);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();

      services.sharedLinks.share('https://www.instagram.com/p/AAAAA11/');
      await tester.pumpAndSettle();

      expect(DefaultTabController.of(tester.element(find.byType(InstagramTab))).index, 0);
      expect(services.extractor.calls.single.shortcode, 'AAAAA11');
      expect(find.byKey(InstagramDownloadCard.resultKey), findsOneWidget);
    });

    testWidgets('a second share during a download asks to wait', (tester) async {
      final gate = Completer<ResolvedInstagramVideo>();
      final services = TestServices(extractor: FakeInstagramExtractor((_) => gate.future));
      await tester.pumpApp(services);

      services.sharedLinks.share('https://www.instagram.com/p/AAAAA11/');
      await tester.pump();
      services.sharedLinks.share('https://www.instagram.com/p/BBBBB22/');
      await tester.pump();

      expect(find.text('Please wait for the current download to finish.'), findsOneWidget);
      expect(services.extractor.calls, hasLength(1));
      gate.complete(ResolvedInstagramVideo(
          shortcode: 'AAAAA11', videoUrl: Uri.parse('https://cdn.example.com/a.mp4')));
      await tester.pumpAndSettle();
    });
  });

  group('copied Instagram link suggestion', () {
    const copied = 'https://www.instagram.com/reel/C9abCd12/?igsh=abc';

    testWidgets('is offered when the app opens and downloads in one tap', (tester) async {
      _mockClipboard(tester, copied);
      final services = TestServices();
      await tester.pumpApp(services);

      expect(_banner, findsOneWidget);
      expect(find.text('Link copied'), findsOneWidget);
      expect(find.text('C9abCd12'), findsOneWidget);

      await tester.tap(find.descendant(of: _banner, matching: find.text('Download')));
      await tester.pumpAndSettle();

      expect(_banner, findsNothing);
      expect(services.extractor.calls.single.shortcode, 'C9abCd12');
      expect(_fieldText(tester), copied);
    });

    testWidgets('is not offered again after downloading or dismissing', (tester) async {
      _mockClipboard(tester, copied);
      await tester.pumpApp(TestServices());

      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(_banner, findsNothing);

      await _resumeApp(tester);
      expect(_banner, findsNothing);
    });

    testWidgets('appears when coming back to the app with a newly copied link',
        (tester) async {
      _mockClipboard(tester, null);
      await tester.pumpApp(TestServices());
      expect(_banner, findsNothing);

      _mockClipboard(tester, 'Look at this https://www.instagram.com/p/AAAAA11/');
      await _resumeApp(tester);

      expect(_banner, findsOneWidget);
      expect(find.text('AAAAA11'), findsOneWidget);
    });

    testWidgets('is not offered for other text, typed links or saved videos', (tester) async {
      _mockClipboard(tester, 'https://www.youtube.com/watch?v=abc');
      await tester.pumpApp(TestServices());
      expect(_banner, findsNothing);
    });

    testWidgets('is not offered for a video already in the collection', (tester) async {
      _mockClipboard(tester, copied);
      await tester.pumpApp(TestServices()..library.seed(MediaSource.instagram, 'ig_C9abCd12@x.mp4'));
      expect(_banner, findsNothing);
    });

    testWidgets('hides as soon as the user types a link themselves', (tester) async {
      _mockClipboard(tester, copied);
      await tester.pumpApp(TestServices());
      expect(_banner, findsOneWidget);

      await tester.enterText(_field, 'https://www.instagram.com/p/OTHER123/');
      await tester.pumpAndSettle();
      expect(_banner, findsNothing);
    });

    testWidgets('does not read the clipboard while a link is in the field', (tester) async {
      final reads = _mockClipboard(tester, copied);
      await tester.pumpApp(TestServices());
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.enterText(_field, 'https://www.instagram.com/p/OTHER123/');
      await tester.pumpAndSettle();
      final before = reads.value;

      await _resumeApp(tester);
      expect(reads.value, before);
    });
  });

  group('labels stay on one line on small phones', () {
    for (final size in const [Size(320, 640), Size(360, 740), Size(393, 852)]) {
      testWidgets('${size.width.toInt()} px wide', (tester) async {
        _mockClipboard(tester, 'https://www.instagram.com/reel/AAAAA11/');
        final services = TestServices(
          extractor: FakeInstagramExtractor((link) async => ResolvedInstagramVideo(
                shortcode: link.shortcode,
                videoUrl: Uri.parse('https://cdn.example.com/v.mp4'),
                username: 'natgeosociety',
              )),
        );
        await tester.pumpApp(services, size: size);

        double lineHeightOf(Finder text) => tester.getSize(text).height;
        final bannerTitle = find.text('Link copied');
        expect(lineHeightOf(bannerTitle), lessThan(30), reason: 'banner title wrapped');

        await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
        await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
        await tester.pumpAndSettle();
        final share = find.descendant(
            of: find.widgetWithText(OutlinedButton, 'Share'), matching: find.text('Share'));
        await tester.ensureVisible(share);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(lineHeightOf(share), lessThan(30), reason: 'Share wrapped');
        expect(lineHeightOf(find.text('Open in Instagram')), lessThan(30));
      });
    }
  });

  group('share a saved video', () {
    testWidgets('from the collection menu', (tester) async {
      final services = TestServices()..library.seed(MediaSource.instagram, 'ig_AAAAA11@natgeo.mp4');
      await tester.pumpApp(services);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(services.fileSharer.shared.single, endsWith('ig_AAAAA11@natgeo.mp4'));
    });

    testWidgets('from the downloaded video, with an error if sharing fails', (tester) async {
      final services = TestServices();
      services.fileSharer.succeed = false;
      await tester.pumpApp(services);
      await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
      await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
      await tester.pumpAndSettle();

      final share = find.widgetWithText(OutlinedButton, 'Share');
      await tester.ensureVisible(share);
      await tester.pumpAndSettle();
      await tester.tap(share);
      await tester.pumpAndSettle();

      expect(services.fileSharer.shared.single, endsWith('ig_C9abCd12.mp4'));
      expect(find.text('Could not share this file.'), findsOneWidget);
    });

    testWidgets('WhatsApp saved photos can be shared too', (tester) async {
      final services = TestServices()..library.seed(MediaSource.whatsapp, 'wa_pic.jpg');
      await tester.pumpApp(services);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(WhatsAppTab.savedSegmentKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();

      expect(services.fileSharer.shared.single, endsWith('wa_pic.jpg'));
    });
  });

  group('WhatsApp first-run guide', () {
    Future<TestServices> openGuide(WidgetTester tester, StorageAccess access) async {
      final services = TestServices();
      services.permission.checkResult = access;
      await tester.pumpApp(services);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();
      return services;
    }

    testWidgets('explains the steps and privacy before asking', (tester) async {
      final services = await openGuide(tester, StorageAccess.denied);

      expect(find.byType(StatusAccessGuide), findsOneWidget);
      expect(find.text('Save WhatsApp statuses'), findsOneWidget);
      expect(find.textContaining('Allow access to manage all files'), findsOneWidget);
      expect(find.textContaining('Nothing is uploaded'), findsOneWidget);
      expect(services.permission.requests, 0, reason: 'no system prompt before the user asks');

      await tester.ensureVisible(find.byKey(StatusAccessGuide.actionKey));
      await tester.tap(find.byKey(StatusAccessGuide.actionKey));
      await tester.pumpAndSettle();
      expect(services.permission.requests, 1);
    });

    testWidgets('guides to Settings after a permanent denial', (tester) async {
      final services = await openGuide(tester, StorageAccess.permanentlyDenied);

      expect(find.textContaining('Open Permissions'), findsOneWidget);
      await tester.ensureVisible(find.byKey(StatusAccessGuide.actionKey));
      await tester.tap(find.byKey(StatusAccessGuide.actionKey));
      await tester.pumpAndSettle();
      expect(services.permission.settingsOpened, 1);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      final services = TestServices();
      services.permission.checkResult = StorageAccess.denied;
      await tester.pumpApp(services, size: const Size(320, 568), textScale: 1.4);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(StatusAccessGuide), findsOneWidget);
    });
  });

  group('Open WhatsApp shortcut', () {
    testWidgets('opens WhatsApp from the empty statuses screen', (tester) async {
      final services = TestServices();
      await tester.pumpApp(services);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open WhatsApp'));
      await tester.pumpAndSettle();
      expect(services.appLauncher.opened, 1);
    });

    testWidgets('explains when WhatsApp is not installed', (tester) async {
      final services = TestServices(
        whatsApp: FakeWhatsAppStatusService(
            result: const StatusScanResult(folderFound: false, statuses: [])),
      );
      services.appLauncher.installed = false;
      await tester.pumpApp(services);
      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp is not installed on this phone.'), findsOneWidget);
    });
  });
}
