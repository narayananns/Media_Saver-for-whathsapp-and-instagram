import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/whatsapp/whatsapp_tab.dart';
import 'package:media_saver/ui/widgets/brand_logo.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

void main() {
  testWidgets('opens straight to the home page with two tabs, no login', (tester) async {
    await tester.pumpApp(TestServices());

    expect(find.text('Media Saver'), findsOneWidget);
    expect(find.byKey(HomePage.instagramTabKey), findsOneWidget);
    expect(find.byKey(HomePage.whatsappTabKey), findsOneWidget);
    expect(find.byType(InstagramTab), findsOneWidget);
    expect(find.byKey(InstagramDownloadCard.urlFieldKey), findsOneWidget);
    expect(find.byKey(InstagramDownloadCard.downloadButtonKey), findsOneWidget);
  });

  testWidgets('tab bar shows the Instagram and WhatsApp logos', (tester) async {
    await tester.pumpApp(TestServices());

    BrandLogo logoIn(Finder tab) =>
        tester.widget<BrandLogo>(find.descendant(of: tab, matching: find.byType(BrandLogo)));
    expect(logoIn(find.byKey(HomePage.instagramTabKey)).source, MediaSource.instagram);
    expect(logoIn(find.byKey(HomePage.whatsappTabKey)).source, MediaSource.whatsapp);
    expect(find.bySemanticsLabel('Instagram logo'), findsWidgets);
    expect(find.bySemanticsLabel('WhatsApp logo'), findsWidgets);
  });

  testWidgets('tapping the WhatsApp tab shows the status saver', (tester) async {
    final services = TestServices()
      ..whatsApp.result = null; // folder found, no statuses
    await tester.pumpApp(services);

    await tester.tap(find.byKey(HomePage.whatsappTabKey));
    await tester.pumpAndSettle();

    expect(find.byType(WhatsAppTab), findsOneWidget);
    expect(find.byKey(WhatsAppTab.statusesSegmentKey), findsOneWidget);
    expect(find.text('No statuses yet'), findsOneWidget);

    await tester.tap(find.byKey(HomePage.instagramTabKey));
    await tester.pumpAndSettle();
    expect(find.byKey(InstagramDownloadCard.urlFieldKey), findsOneWidget);
  });

  testWidgets('swiping switches tabs', (tester) async {
    await tester.pumpApp(TestServices());

    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();

    expect(find.byKey(WhatsAppTab.savedSegmentKey), findsOneWidget);
  });

  testWidgets('supports dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpApp(TestServices());

    final context = tester.element(find.byType(HomePage));
    expect(Theme.of(context).brightness, Brightness.dark);
  });
}
