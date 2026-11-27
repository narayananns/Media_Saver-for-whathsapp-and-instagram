import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/theme.dart';
import 'package:media_saver/ui/whatsapp/whatsapp_tab.dart';
import 'package:media_saver/ui/widgets/media_grids.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// Icon glyphs are drawn with their own icon fonts; everything else must be
/// Inter.
bool _isIconFont(String? family) =>
    family == 'MaterialIcons' ||
    family == 'CupertinoIcons' ||
    (family?.contains('font_awesome_flutter') ?? false);

/// Every piece of text currently rendered, with the font it resolves to.
List<({String text, String? family})> _renderedText(WidgetTester tester) {
  final result = <({String text, String? family})>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    void visit(InlineSpan span, String? inherited) {
      final family = span.style?.fontFamily ?? inherited;
      if (span is TextSpan) {
        if ((span.text ?? '').trim().isNotEmpty) {
          result.add((text: span.text!, family: family));
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, family);
        }
      }
    }

    visit(paragraph.text, null);
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final editable = element.widget as EditableText;
    result.add((text: 'EditableText(${editable.controller.text})', family: editable.style.fontFamily));
  }
  return result;
}

void _expectInterOnly(WidgetTester tester, String screen) {
  final offenders = _renderedText(tester)
      .where((t) => !_isIconFont(t.family) && t.family != AppTheme.fontFamily)
      .toList();
  expect(offenders, isEmpty, reason: 'Non-Inter text on "$screen": $offenders');
}

void main() {
  test('Inter is bundled with all weights used by the app, plus its license', () async {
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final inter = manifest.cast<Map<String, dynamic>>().singleWhere((f) => f['family'] == 'Inter');
    final fonts = (inter['fonts'] as List).cast<Map<String, dynamic>>();
    expect(fonts.map((f) => f['weight']), unorderedEquals([400, 500, 600, 700]));
    for (final font in fonts) {
      final data = await rootBundle.load(font['asset'] as String);
      expect(data.lengthInBytes, greaterThan(100000), reason: font['asset'] as String);
    }
    expect(await rootBundle.loadString('assets/fonts/inter/OFL.txt'),
        contains('SIL Open Font License'));
  });

  test('every theme text style uses Inter, in light and dark', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final styles = <String, TextStyle?>{
        'displayLarge': theme.textTheme.displayLarge,
        'headlineMedium': theme.textTheme.headlineMedium,
        'titleLarge': theme.textTheme.titleLarge,
        'titleMedium': theme.textTheme.titleMedium,
        'bodyLarge': theme.textTheme.bodyLarge,
        'bodyMedium': theme.textTheme.bodyMedium,
        'bodySmall': theme.textTheme.bodySmall,
        'labelLarge': theme.textTheme.labelLarge,
        'labelSmall': theme.textTheme.labelSmall,
        'primaryTextTheme.titleLarge': theme.primaryTextTheme.titleLarge,
      };
      styles.forEach((name, style) =>
          expect(style?.fontFamily, AppTheme.fontFamily, reason: name));
      expect(AppTheme.primaryButtonStyle.textStyle?.resolve({})?.fontFamily,
          AppTheme.fontFamily);
    }
  });

  testWidgets('the whole app renders in Inter only', (tester) async {
    final services = TestServices(
      whatsApp: FakeWhatsAppStatusService(
        result: StatusScanResult(folderFound: true, statuses: [fakeStatus('a.mp4')]),
      ),
    )..library.seed(MediaSource.instagram, 'ig_DYK5yTbkVyJ@natgeosociety.mp4');
    await tester.pumpApp(services);
    _expectInterOnly(tester, 'Instagram tab');

    // Validation error + download result + collection.
    await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'validation error');

    await tester.enterText(find.byKey(InstagramDownloadCard.urlFieldKey),
        'https://www.instagram.com/reel/C9abCd12/');
    await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'downloaded video');

    // Menu, dialog, snack bar.
    await tester.scrollUntilVisible(find.byType(SavedMediaGrid), 300,
        scrollable: find.byType(Scrollable).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options').first);
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'collection menu');
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'remove dialog');
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pump();
    _expectInterOnly(tester, 'snack bar');
    await tester.pumpAndSettle();

    // WhatsApp statuses and saved collection.
    await tester.tap(find.byKey(HomePage.whatsappTabKey));
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'WhatsApp statuses');
    await tester.tap(find.byKey(WhatsAppTab.savedSegmentKey));
    await tester.pumpAndSettle();
    _expectInterOnly(tester, 'WhatsApp saved');
  });

  testWidgets('error states render in Inter', (tester) async {
    final services = TestServices(
      extractor: FakeInstagramExtractor(
          (_) async => throw const MediaNotFoundException('No video found.')),
    );
    await tester.pumpApp(services);
    await tester.enterText(find.byKey(InstagramDownloadCard.urlFieldKey),
        'https://www.instagram.com/p/C9abCd12/');
    await tester.tap(find.byKey(InstagramDownloadCard.downloadButtonKey));
    await tester.pumpAndSettle();

    expect(find.text('No video found.'), findsOneWidget);
    _expectInterOnly(tester, 'error banner');
  });
}
