import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_saver/controllers/instagram_download_controller.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/services/media_library.dart';
import 'package:media_saver/services/video_downloader.dart';
import 'package:path/path.dart' as p;

import '../helpers/fakes.dart';

/// Runs the real extractor → downloader → library pipeline against a fake
/// "internet" (MockClient) and a temporary directory standing in for the
/// device storage.
void main() {
  late Directory root;
  late Directory temp;
  late FakeGallerySaver gallery;
  late MediaLibrary library;
  late List<String> requests;
  late bool offline;
  late int instagramStatus;
  final videoBytes = List<int>.generate(4096, (i) => i % 256);

  const cdn = 'https://scontent.cdninstagram.com/v/reel.mp4?oh=1&oe=2';

  http.Client fakeInternet() => MockClient.streaming((request, _) async {
        requests.add('${request.method} ${request.url.host}${request.url.path}');
        if (offline) throw const SocketException('offline');
        if (request.url.host == 'scontent.cdninstagram.com') {
          return http.StreamedResponse(
            Stream.fromIterable([videoBytes.sublist(0, 2048), videoBytes.sublist(2048)]),
            200,
            contentLength: videoBytes.length,
            headers: {'content-type': 'video/mp4'},
          );
        }
        final body = instagramStatus == 200
            ? jsonEncode({
                'data': {
                  'xdt_shortcode_media': {'is_video': true, 'video_url': cdn},
                },
              })
            : '';
        return http.StreamedResponse(
            Stream.value(utf8.encode(body)), instagramStatus);
      });

  InstagramDownloadController buildController() {
    final client = fakeInternet();
    return InstagramDownloadController(
      extractor: InstagramExtractor(client: client),
      downloader: VideoDownloader(client: client, tempDirectory: () async => temp),
      library: library,
    );
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('e2e_root');
    temp = await Directory.systemTemp.createTemp('e2e_temp');
    gallery = FakeGallerySaver();
    library = MediaLibrary(rootDirectory: () async => root, gallerySaver: gallery);
    requests = [];
    offline = false;
    instagramStatus = 200;
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  test('downloads a reel into the Instagram collection and the gallery', () async {
    final controller = buildController();
    final phases = <DownloadPhase>[];
    final progress = <double?>[];
    controller.addListener(() {
      if (phases.isEmpty || phases.last != controller.phase) phases.add(controller.phase);
      if (controller.phase == DownloadPhase.downloading) progress.add(controller.progress);
    });

    await controller.download('https://www.instagram.com/reel/C9abCd12/?igsh=abc');

    expect(phases, [
      DownloadPhase.resolving,
      DownloadPhase.downloading,
      DownloadPhase.saving,
      DownloadPhase.completed,
    ]);
    expect(progress.whereType<double>(), containsAllInOrder([0.0, 0.5, 1.0]));
    expect(controller.error, isNull);
    expect(controller.wasAlreadySaved, isFalse);
    expect(controller.galleryWarning, isNull);

    final saved = File(p.join(root.path, 'instagram', 'ig_C9abCd12.mp4'));
    expect(await saved.readAsBytes(), videoBytes);
    expect(temp.listSync(), isEmpty, reason: 'temp download is moved, not copied');
    expect(gallery.saved.single.album, 'Media Saver Instagram');
    expect(library.items(MediaSource.instagram).single.name, 'ig_C9abCd12.mp4');
    expect(controller.latest!.file.path, saved.path, reason: 'shown inline');
    expect(requests.last, 'GET scontent.cdninstagram.com/v/reel.mp4');
  });

  test('names the file after the account and still detects it as downloaded', () async {
    final controller = InstagramDownloadController(
      extractor: FakeInstagramExtractor((link) async => ResolvedInstagramVideo(
            shortcode: link.shortcode,
            videoUrl: Uri.parse(cdn),
            username: 'natgeo',
          )),
      downloader: VideoDownloader(client: fakeInternet(), tempDirectory: () async => temp),
      library: library,
    );

    await controller.download('https://www.instagram.com/reel/C9abCd12/');
    final saved = library.items(MediaSource.instagram).single;
    expect(saved.name, 'ig_C9abCd12@natgeo.mp4');
    expect(saved.instagramUsername, 'natgeo');
    expect(saved.displayTitle, '@natgeo');

    requests.clear();
    await controller.download('https://www.instagram.com/p/C9abCd12/');
    expect(controller.wasAlreadySaved, isTrue);
    expect(controller.latest!.name, 'ig_C9abCd12@natgeo.mp4');
    expect(requests, isEmpty);
  });

  test('file name helpers', () {
    expect(InstagramDownloadController.fileNameFor('ABC123'), 'ig_ABC123.mp4');
    expect(InstagramDownloadController.fileNameFor('ABC123', 'a.b'), 'ig_ABC123@a.b.mp4');
    expect(InstagramDownloadController.isFileFor('ig_ABC123@a.b.mp4', 'ABC123'), isTrue);
    expect(InstagramDownloadController.isFileFor('ig_ABC123.mp4', 'ABC123'), isTrue);
    expect(InstagramDownloadController.isFileFor('ig_ABC1234.mp4', 'ABC123'), isFalse);
    expect(InstagramDownloadController.isFileFor('ig_ABC1234@x.mp4', 'ABC123'), isFalse);
  });

  test('does not download the same post twice', () async {
    final controller = buildController();
    await controller.download('https://www.instagram.com/p/C9abCd12/');
    requests.clear();

    await controller.download('instagram.com/reel/C9abCd12');

    expect(controller.phase, DownloadPhase.completed);
    expect(controller.wasAlreadySaved, isTrue);
    expect(controller.latest!.name, 'ig_C9abCd12.mp4', reason: 'existing video is shown');
    expect(requests, isEmpty);
    expect(library.items(MediaSource.instagram), hasLength(1));
  });

  test('invalid links fail immediately without network access', () async {
    final controller = buildController();

    await controller.download('https://www.youtube.com/watch?v=abc');

    expect(controller.phase, DownloadPhase.failed);
    expect(controller.error, 'Only Instagram links are supported');
    expect(requests, isEmpty);
  });

  test('offline devices get a connection error', () async {
    offline = true;
    final controller = buildController();

    await controller.download('https://www.instagram.com/p/C9abCd12/');

    expect(controller.phase, DownloadPhase.failed);
    expect(controller.error, contains('internet'));
    expect(library.items(MediaSource.instagram), isEmpty);
  });

  test('posts without a video report a clear error', () async {
    instagramStatus = 404;
    final controller = buildController();

    await controller.download('https://www.instagram.com/p/C9abCd12/');

    expect(controller.phase, DownloadPhase.failed);
    expect(controller.error, contains('private or deleted'));
  });

  test('gallery denial still keeps the video in the app', () async {
    gallery.error = const PermissionDeniedException('Gallery access was denied.');
    final controller = buildController();

    await controller.download('https://www.instagram.com/p/C9abCd12/');

    expect(controller.phase, DownloadPhase.completed);
    expect(controller.galleryWarning, 'Gallery access was denied.');
    expect(controller.latest, isNotNull);
    expect(library.items(MediaSource.instagram), hasLength(1));
  });

  test('ignores a second request while busy; dismiss hides the video', () async {
    final services = TestServices();
    final controller = InstagramDownloadController(
      extractor: services.extractor,
      downloader: services.downloader,
      library: services.library,
    );

    final first = controller.download('https://www.instagram.com/p/AAAAA11/');
    expect(controller.isBusy, isTrue);
    await controller.download('https://www.instagram.com/p/BBBBB22/');
    await first;

    expect(services.extractor.calls.map((l) => l.shortcode), ['AAAAA11']);
    expect(controller.phase, DownloadPhase.completed);

    controller.dismissLatest();
    expect(controller.phase, DownloadPhase.idle);
    expect(controller.latest, isNull);
    expect(services.library.items(MediaSource.instagram), hasLength(1),
        reason: 'dismissing does not delete');
  });

  test('clearError only clears failures, never the shown video', () async {
    final services = TestServices();
    final controller = InstagramDownloadController(
      extractor: services.extractor,
      downloader: services.downloader,
      library: services.library,
    );
    await controller.download('https://www.instagram.com/p/AAAAA11/');
    controller.clearError();
    expect(controller.latest, isNotNull);

    await controller.download('not a link');
    expect(controller.phase, DownloadPhase.failed);
    controller.clearError();
    expect(controller.phase, DownloadPhase.idle);
    expect(controller.error, isNull);
  });

  test('removing the shown video from the collection hides it', () async {
    final controller = buildController();
    await controller.download('https://www.instagram.com/p/C9abCd12/');
    expect(controller.latest, isNotNull);

    await library.delete(controller.latest!);

    expect(controller.latest, isNull);
    expect(controller.phase, DownloadPhase.idle);
  });

  test('unexpected errors are reported generically', () async {
    final services = TestServices(
      extractor: FakeInstagramExtractor((_) async => throw StateError('boom')),
    );
    final controller = InstagramDownloadController(
      extractor: services.extractor,
      downloader: services.downloader,
      library: services.library,
    );

    await controller.download('https://www.instagram.com/p/AAAAA11/');

    expect(controller.phase, DownloadPhase.failed);
    expect(controller.error, 'Something went wrong. Please try again.');
  });
}
