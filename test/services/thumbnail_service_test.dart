import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/services/thumbnail_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory cache;
  late List<String> grabbed;
  final modified = DateTime(2026, 9, 28, 18, 50);

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('thumb_cache');
    grabbed = [];
  });
  tearDown(() async => cache.delete(recursive: true));

  /// Writes a fake JPEG, like the native plugin does.
  Future<bool> fakeGrabber(String video, String image, int size) async {
    grabbed.add(video);
    await File(image).writeAsBytes([0xFF, 0xD8, 0xFF]);
    return true;
  }

  NativeThumbnailService service({FrameGrabber? grabber, int maxConcurrent = 2}) =>
      NativeThumbnailService(
        cacheDirectory: () async => cache,
        grabber: grabber ?? fakeGrabber,
        maxConcurrent: maxConcurrent,
      );

  test('creates a JPEG in the cache folder', () async {
    final thumb = await service()
        .thumbnailFor(File('/statuses/a.mp4'), sizeBytes: 10, modified: modified);

    expect(thumb, isNotNull);
    expect(p.dirname(thumb!.path), p.join(cache.path, 'thumbnails'));
    expect(thumb.path, endsWith('.jpg'));
    expect(await thumb.readAsBytes(), [0xFF, 0xD8, 0xFF]);
  });

  test('decodes each video once, also for simultaneous requests', () async {
    final s = service();
    final video = File('/statuses/a.mp4');
    final results = await Future.wait([
      s.thumbnailFor(video, sizeBytes: 10, modified: modified),
      s.thumbnailFor(video, sizeBytes: 10, modified: modified),
    ]);
    await s.thumbnailFor(video, sizeBytes: 10, modified: modified);

    expect(results[0]!.path, results[1]!.path);
    expect(grabbed, ['/statuses/a.mp4']);
  });

  test('reuses the disk cache after an app restart', () async {
    final video = File('/statuses/a.mp4');
    await service().thumbnailFor(video, sizeBytes: 10, modified: modified);
    await service().thumbnailFor(video, sizeBytes: 10, modified: modified);
    expect(grabbed, hasLength(1));
  });

  test('a changed file gets a new thumbnail', () async {
    final s = service();
    final video = File('/statuses/a.mp4');
    final first = await s.thumbnailFor(video, sizeBytes: 10, modified: modified);
    final second = await s.thumbnailFor(video,
        sizeBytes: 11, modified: modified.add(const Duration(seconds: 1)));
    expect(first!.path, isNot(second!.path));
    expect(grabbed, hasLength(2));
  });

  test('never decodes more than maxConcurrent videos at once', () async {
    var running = 0;
    var peak = 0;
    final gates = <Completer<void>>[];
    Future<bool> slowGrabber(String video, String image, int size) async {
      running++;
      peak = running > peak ? running : peak;
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
      await File(image).writeAsBytes([1]);
      running--;
      return true;
    }

    final s = service(grabber: slowGrabber, maxConcurrent: 2);
    final futures = [
      for (var i = 0; i < 6; i++)
        s.thumbnailFor(File('/statuses/$i.mp4'), sizeBytes: i + 1, modified: modified),
    ];
    // Release decodes one by one as they start (file I/O timing varies, so
    // wait for each decode to begin rather than assuming it already has).
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    var released = 0;
    while (released < 6) {
      expect(DateTime.now().isBefore(deadline), isTrue, reason: 'decodes stalled');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(running, lessThanOrEqualTo(2));
      if (gates.length > released) gates[released++].complete();
    }
    final results = await Future.wait(futures);

    expect(peak, 2);
    expect(results.every((f) => f != null), isTrue);
  });

  test('returns null when the frame cannot be read and retries later', () async {
    var fail = true;
    Future<bool> flaky(String video, String image, int size) async {
      grabbed.add(video);
      if (fail) throw Exception('corrupt video');
      await File(image).writeAsBytes([1]);
      return true;
    }

    final s = service(grabber: flaky);
    final video = File('/statuses/broken.mp4');
    expect(await s.thumbnailFor(video, sizeBytes: 1, modified: modified), isNull);

    fail = false;
    expect(await s.thumbnailFor(video, sizeBytes: 1, modified: modified), isNotNull);
    expect(grabbed, hasLength(2));
  });

  test('a grabber reporting false yields null', () async {
    final s = service(grabber: (_, _, _) async => false);
    expect(
        await s.thumbnailFor(File('/x.mp4'), sizeBytes: 1, modified: modified), isNull);
  });

  test('cache keys are stable and file-name safe', () {
    final a = NativeThumbnailService.cacheKey('/a.mp4', 10, modified);
    expect(a, NativeThumbnailService.cacheKey('/a.mp4', 10, modified));
    expect(a, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(a, isNot(NativeThumbnailService.cacheKey('/b.mp4', 10, modified)));
    expect(a, isNot(NativeThumbnailService.cacheKey('/a.mp4', 11, modified)));
  });
}
