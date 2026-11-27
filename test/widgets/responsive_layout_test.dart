import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/player/inline_video_player.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

TestServices _populated() {
  final services = TestServices(
    whatsApp: FakeWhatsAppStatusService(
      result: StatusScanResult(
        folderFound: true,
        statuses: [for (var i = 0; i < 8; i++) fakeStatus('s$i.mp4', minutesAgo: i)],
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    services.library.seed(MediaSource.instagram, 'ig_video_with_a_long_name_$i.mp4');
  }
  return services;
}

/// Scrolls the visible tab until its grid is built, then reads its columns.
Future<int> _columns(WidgetTester tester) async {
  final scrollable = find.byWidgetPredicate((w) =>
      w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
  await tester.scrollUntilVisible(find.byType(SliverGrid), 200, scrollable: scrollable);
  final grid = tester.widget<SliverGrid>(find.byType(SliverGrid).first);
  return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount).crossAxisCount;
}

void main() {
  inlineResultLayoutTests();

  const sizes = {
    'small phone': Size(320, 568),
    'phone': Size(393, 852),
    'phone landscape': Size(852, 393),
    'tablet portrait': Size(820, 1180),
    'tablet landscape': Size(1366, 1024),
  };

  const expectedColumns = {
    'small phone': 2,
    'phone': 2,
    'phone landscape': 4,
    'tablet portrait': 4,
    'tablet landscape': 6,
  };

  sizes.forEach((name, size) {
    testWidgets('$name: lays out both tabs without overflow', (tester) async {
      await tester.pumpApp(_populated(), size: size);

      expect(tester.takeException(), isNull);
      expect(await _columns(tester), expectedColumns[name]);

      // The form never stretches wider than 640 px + card padding.
      final cardWidth = tester.getSize(find.byType(InstagramDownloadCard)).width;
      expect(cardWidth, lessThanOrEqualTo(640));
      expect(cardWidth, lessThanOrEqualTo(size.width - 32));

      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(await _columns(tester), expectedColumns[name]);
    });
  });

  testWidgets('large accessibility text still fits on a small phone', (tester) async {
    await tester.pumpApp(_populated(), size: const Size(360, 740), textScale: 1.5);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(HomePage.whatsappTabKey));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

void inlineResultLayoutTests() {
  for (final size in const [Size(320, 568), Size(852, 393), Size(1366, 1024)]) {
    testWidgets('downloaded video preview fits at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      await tester.pumpApp(TestServices(), size: size, textScale: 1.3);
      await tester.enterText(find.byKey(InstagramDownloadCard.urlFieldKey),
          'https://www.instagram.com/reel/C9abCd12/');
      await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final preview = tester.getSize(find.byType(InlineVideoPlayer));
      expect(preview.height, lessThanOrEqualTo(size.height * 0.6 + 1));
      expect(preview.width, lessThanOrEqualTo(640));
    });
  }
}
