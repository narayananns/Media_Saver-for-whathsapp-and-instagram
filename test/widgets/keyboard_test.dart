import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/ui/home_page.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/player/video_player_page.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

final _field = find.byKey(InstagramDownloadCard.urlFieldKey);
final _button = find.byKey(InstagramDownloadCard.downloadButtonKey);

bool _fieldFocused(WidgetTester tester) => tester
    .state<EditableTextState>(find.descendant(of: _field, matching: find.byType(EditableText)))
    .widget
    .focusNode
    .hasFocus;

void _expectKeyboardClosed(WidgetTester tester) {
  expect(_fieldFocused(tester), isFalse, reason: 'text field should not be focused');
  expect(tester.testTextInput.isVisible, isFalse, reason: 'keyboard should be hidden');
}

Future<void> _focusField(WidgetTester tester) async {
  await tester.tap(_field);
  await tester.pump();
  expect(_fieldFocused(tester), isTrue);
  expect(tester.testTextInput.isVisible, isTrue);
}

/// Pumps frames without waiting for endless animations (the full-screen
/// player shows a spinner while the video plugin is unavailable in tests).
Future<void> _settleBriefly(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('tapping outside the text field closes the keyboard', () {
    testWidgets('on empty space', (tester) async {
      await tester.pumpApp(TestServices());
      await _focusField(tester);

      await tester.tap(find.text('Instagram collection'));
      await tester.pump();

      _expectKeyboardClosed(tester);
    });

    testWidgets('on the card header', (tester) async {
      await tester.pumpApp(TestServices());
      await _focusField(tester);

      await tester.tap(find.text('Download Instagram video'));
      await tester.pump();

      _expectKeyboardClosed(tester);
    });

    testWidgets('on the Download button (and the tap still works)', (tester) async {
      final services = TestServices();
      await tester.pumpApp(services);
      await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(_button);
      await tester.pumpAndSettle();

      _expectKeyboardClosed(tester);
      expect(services.extractor.calls, hasLength(1), reason: 'download still started');
    });

    testWidgets('when switching to the WhatsApp tab and back', (tester) async {
      await tester.pumpApp(TestServices());
      await _focusField(tester);

      await tester.tap(find.byKey(HomePage.whatsappTabKey));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.byKey(HomePage.instagramTabKey));
      await tester.pumpAndSettle();
      _expectKeyboardClosed(tester);
    });

    testWidgets('when starting to scroll', (tester) async {
      await tester.pumpApp(TestServices()..library.seed(MediaSource.instagram, 'ig_ABCDE12.mp4'));
      await _focusField(tester);

      await tester.drag(find.text('Instagram collection'), const Offset(0, -200));
      await tester.pumpAndSettle();

      _expectKeyboardClosed(tester);
    });
  });

  testWidgets('touches inside the field keep the keyboard open', (tester) async {
    await tester.pumpApp(TestServices());
    await _focusField(tester);

    await tester.tap(_field); // move the caret
    await tester.pump();
    await tester.tap(find.byTooltip('Paste')); // suffix button is part of the field
    await tester.pump();

    expect(_fieldFocused(tester), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('pressing Done on the keyboard closes it and starts the download',
      (tester) async {
    final services = TestServices();
    await tester.pumpApp(services);
    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    _expectKeyboardClosed(tester);
    expect(services.extractor.calls, hasLength(1));
  });

  group('the keyboard does not come back after leaving a screen', () {
    testWidgets('reported flow: download → full screen → back', (tester) async {
      await tester.pumpApp(TestServices());
      await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
      await tester.tap(_button);
      await tester.pumpAndSettle();

      final fullScreen = find.byTooltip('Full screen');
      await tester.ensureVisible(fullScreen);
      await tester.pumpAndSettle();
      await tester.tap(fullScreen);
      await _settleBriefly(tester);
      expect(find.byType(VideoPlayerPage), findsOneWidget);

      await tester.pageBack();
      await _settleBriefly(tester);

      expect(find.byType(VideoPlayerPage), findsNothing);
      _expectKeyboardClosed(tester);
    });

    testWidgets('a screen opened while typing does not restore the keyboard', (tester) async {
      await tester.pumpApp(TestServices());
      await _focusField(tester);

      // Open a screen programmatically, while the field still has focus.
      Navigator.of(tester.element(_field)).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Other screen')),
      ));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);

      Navigator.of(tester.element(find.text('Other screen'))).pop();
      await tester.pumpAndSettle();

      _expectKeyboardClosed(tester);
    });

    testWidgets('closing the collection menu and dialog', (tester) async {
      final services = TestServices()..library.seed(MediaSource.instagram, 'ig_ABCDE12.mp4');
      await tester.pumpApp(services);
      await _focusField(tester);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      _expectKeyboardClosed(tester);
    });

    testWidgets('playing a collection video in full screen and returning', (tester) async {
      final services = TestServices()..library.seed(MediaSource.instagram, 'ig_ABCDE12.mp4');
      await tester.pumpApp(services);
      await _focusField(tester);

      await tester.tap(find.text('ig_ABCDE12.mp4'));
      await _settleBriefly(tester);
      expect(find.byType(VideoPlayerPage), findsOneWidget);
      await tester.pageBack();
      await _settleBriefly(tester);

      _expectKeyboardClosed(tester);
    });
  });

  testWidgets('the field can be focused again normally afterwards', (tester) async {
    await tester.pumpApp(TestServices());
    await _focusField(tester);
    await tester.tap(find.text('Instagram collection'));
    await tester.pump();
    _expectKeyboardClosed(tester);

    await _focusField(tester);
  });
}
