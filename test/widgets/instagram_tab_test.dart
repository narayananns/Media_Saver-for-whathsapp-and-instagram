import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/ui/instagram/instagram_tab.dart';
import 'package:media_saver/ui/player/inline_video_player.dart';
import 'package:media_saver/ui/widgets/media_grids.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

final _field = find.byKey(InstagramDownloadCard.urlFieldKey);
final _button = find.byKey(InstagramDownloadCard.downloadButtonKey);

void main() {
  testWidgets('shows an empty collection initially', (tester) async {
    await tester.pumpApp(TestServices());

    expect(find.text('Instagram collection'), findsOneWidget);
    expect(find.text('No Instagram videos yet'), findsOneWidget);
  });

  group('validation', () {
    testWidgets('empty field', (tester) async {
      final services = TestServices();
      await tester.pumpApp(services);

      await tester.tap(_button);
      await tester.pumpAndSettle();

      expect(find.text('Please paste an Instagram link'), findsOneWidget);
      expect(services.extractor.calls, isEmpty);
    });

    testWidgets('text that is not a URL', (tester) async {
      final services = TestServices();
      await tester.pumpApp(services);

      await tester.enterText(_field, 'hello there');
      await tester.tap(_button);
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid URL'), findsOneWidget);
      expect(services.extractor.calls, isEmpty);
    });

    testWidgets('a link from another website', (tester) async {
      await tester.pumpApp(TestServices());

      await tester.enterText(_field, 'https://www.youtube.com/watch?v=abc');
      await tester.pumpAndSettle();

      expect(find.text('Only Instagram links are supported'), findsOneWidget);
    });

    testWidgets('an Instagram profile instead of a post', (tester) async {
      await tester.pumpApp(TestServices());

      await tester.enterText(_field, 'https://www.instagram.com/natgeo/');
      await tester.pumpAndSettle();

      expect(find.text('Link must point to a post, reel or IGTV video'), findsOneWidget);
    });

    testWidgets('error clears once the link is fixed', (tester) async {
      await tester.pumpApp(TestServices());

      await tester.enterText(_field, 'bad link');
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid URL'), findsOneWidget);

      await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid URL'), findsNothing);
    });
  });

  testWidgets('downloading a valid link saves it and adds it to the collection',
      (tester) async {
    final services = TestServices();
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/?igsh=x');
    await tester.tap(_button);
    await tester.pumpAndSettle();

    expect(services.extractor.calls.single.shortcode, 'C9abCd12');
    expect(services.downloader.calls.single.toString(),
        'https://cdn.example.com/C9abCd12.mp4');
    // The video is shown right below the form, ready to play...
    final result = find.byKey(InstagramDownloadCard.resultKey);
    expect(result, findsOneWidget);
    expect(find.descendant(of: result, matching: find.byKey(InlineVideoPlayer.playButtonKey)),
        findsOneWidget);
    expect(find.descendant(of: result, matching: find.text('ig_C9abCd12.mp4')), findsOneWidget);
    // ...without the old success banner...
    expect(find.textContaining('Video saved'), findsNothing);
    // ...and it is also part of the collection below.
    expect(find.text('No Instagram videos yet'), findsNothing);
    expect(services.library.items(MediaSource.instagram), hasLength(1));
    await tester.scrollUntilVisible(find.byType(SavedMediaGrid), 300,
        scrollable: find.byType(Scrollable).at(1));
    expect(find.byType(SavedMediaGrid), findsOneWidget);
  });

  testWidgets('Open in Instagram under the video opens the original post', (tester) async {
    final services = TestServices();
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();
    final open = find.widgetWithText(OutlinedButton, 'Open in Instagram');
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();

    expect(services.linkOpener.opened.single.toString(),
        'https://www.instagram.com/p/C9abCd12/');
  });

  testWidgets('closing the preview keeps the video in the collection', (tester) async {
    final services = TestServices();
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close preview'));
    await tester.pumpAndSettle();

    expect(find.byKey(InstagramDownloadCard.resultKey), findsNothing);
    expect(find.text('ig_C9abCd12.mp4'), findsOneWidget, reason: 'collection tile');
  });

  testWidgets('editing the link keeps the shown video', (tester) async {
    await tester.pumpApp(TestServices());
    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();

    await tester.enterText(_field, 'https://www.instagram.com/reel/Other123/');
    await tester.pumpAndSettle();

    expect(find.byKey(InstagramDownloadCard.resultKey), findsOneWidget);
  });

  testWidgets('shows progress and disables the form while downloading', (tester) async {
    final gate = Completer<ResolvedInstagramVideo>();
    final services = TestServices(extractor: FakeInstagramExtractor((_) => gate.future));
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/p/C9abCd12/');
    await tester.tap(_button);
    await tester.pump();

    expect(find.text('Finding video…'), findsOneWidget);
    expect(find.text('Downloading…'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_button).enabled, isFalse);
    expect(tester.widget<TextField>(find.descendant(of: _field, matching: find.byType(TextField))).enabled,
        isFalse);

    gate.complete(ResolvedInstagramVideo(
        shortcode: 'C9abCd12', videoUrl: Uri.parse('https://cdn.example.com/v.mp4')));
    await tester.pumpAndSettle();

    expect(find.text('Download'), findsOneWidget);
    expect(find.byKey(InstagramDownloadCard.resultKey), findsOneWidget);
  });

  testWidgets('shows a friendly error when the video cannot be found', (tester) async {
    final services = TestServices(
      extractor: FakeInstagramExtractor((_) async =>
          throw const MediaNotFoundException('No video found. The post may be private.')),
    );
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/p/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('instagram-error')), findsOneWidget);
    expect(find.text('No video found. The post may be private.'), findsOneWidget);
    expect(services.downloader.calls, isEmpty);
  });

  testWidgets('shows a network error from the downloader', (tester) async {
    final services = TestServices(
      downloader: FakeVideoDownloader(error: const NetworkException('No internet connection.')),
    );
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/p/C9abCd12/');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('No internet connection.'), findsOneWidget);
  });

  testWidgets('already downloaded videos are not fetched again', (tester) async {
    final services = TestServices()..library.seed(MediaSource.instagram, 'ig_C9abCd12.mp4');
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/p/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();

    expect(find.byKey(InstagramDownloadCard.resultKey), findsOneWidget);
    expect(find.textContaining('Already in your collection'), findsOneWidget);
    expect(services.extractor.calls, isEmpty);
    expect(services.downloader.calls, isEmpty);
  });

  testWidgets('paste button fills the field from the clipboard', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'Clipboard.getData') {
        return {'text': ' https://www.instagram.com/reel/C9abCd12/ '};
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpApp(TestServices());

    await tester.tap(find.byTooltip('Paste'));
    await tester.pumpAndSettle();

    expect(find.text('https://www.instagram.com/reel/C9abCd12/'), findsOneWidget);
  });

  testWidgets('collection shows the account name and a thumbnail', (tester) async {
    final services = TestServices(
      extractor: FakeInstagramExtractor((link) async => ResolvedInstagramVideo(
            shortcode: link.shortcode,
            videoUrl: Uri.parse('https://cdn.example.com/v.mp4'),
            username: 'natgeo',
          )),
    );
    await tester.pumpApp(services);

    await tester.enterText(_field, 'https://www.instagram.com/reel/C9abCd12/');
    await tester.tap(_button);
    await tester.pumpAndSettle();

    expect(services.library.items(MediaSource.instagram).single.name,
        'ig_C9abCd12@natgeo.mp4');
    // Inline preview title + collection tile.
    await tester.scrollUntilVisible(find.byType(SavedMediaGrid), 200,
        scrollable: find.byType(Scrollable).at(1));
    expect(find.text('@natgeo'), findsNWidgets(2));
    expect(find.byKey(const Key('video-thumbnail-image')), findsNWidgets(2));
  });

  testWidgets('saved videos can be removed from the collection', (tester) async {
    final services = TestServices()..library.seed(MediaSource.instagram, 'ig_OLD12345.mp4');
    await tester.pumpApp(services);
    expect(find.text('ig_OLD12345.mp4'), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Remove from collection?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(find.text('ig_OLD12345.mp4'), findsNothing);
    expect(find.text('Removed from collection'), findsOneWidget);
    expect(find.text('No Instagram videos yet'), findsOneWidget);
  });

  testWidgets('collection menu opens the post in Instagram', (tester) async {
    final services = TestServices()
      ..library.seed(MediaSource.instagram, 'ig_DYK5yTbkVyJ@natgeosociety.mp4');
    await tester.pumpApp(services);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    await tester.tap(find.text('Open in Instagram'));
    await tester.pumpAndSettle();

    expect(services.linkOpener.opened.single,
        Uri.parse('https://www.instagram.com/p/DYK5yTbkVyJ/'));
  });

  testWidgets('tells the user when Instagram cannot be opened', (tester) async {
    final services = TestServices()..library.seed(MediaSource.instagram, 'ig_DYK5yTbkVyJ.mp4');
    services.linkOpener.succeed = false;
    await tester.pumpApp(services);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open in Instagram'));
    await tester.pumpAndSettle();

    expect(find.text('Could not open Instagram on this device.'), findsOneWidget);
  });

  testWidgets('remove dialog has compact, balanced buttons', (tester) async {
    final services = TestServices()..library.seed(MediaSource.instagram, 'ig_OLD12345.mp4');
    await tester.pumpApp(services);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    final dialog = tester.getSize(find.byType(AlertDialog));
    final remove = tester.getSize(find.widgetWithText(FilledButton, 'Remove'));
    final cancel = tester.getSize(find.widgetWithText(TextButton, 'Cancel'));
    expect(remove.width, lessThan(dialog.width / 2), reason: 'not stretched full width');
    expect(remove.height, cancel.height);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(services.library.items(MediaSource.instagram), hasLength(1));
  });
}
