import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/services/video_downloader.dart';

void main() {
  late Directory temp;
  final url = Uri.parse('https://cdn.example.com/video.mp4');

  setUp(() async => temp = await Directory.systemTemp.createTemp('downloader_test'));
  tearDown(() async => temp.delete(recursive: true));

  VideoDownloader downloader(MockClient client) =>
      VideoDownloader(client: client, tempDirectory: () async => temp);

  MockClient streaming(List<List<int>> chunks,
          {int status = 200, String type = 'video/mp4', bool withLength = true}) =>
      MockClient.streaming((request, _) async => http.StreamedResponse(
            Stream.fromIterable(chunks),
            status,
            contentLength:
                withLength ? chunks.fold<int>(0, (sum, c) => sum + c.length) : null,
            headers: {'content-type': type},
            request: request,
          ));

  test('streams the video to a temp file and reports progress', () async {
    final progress = <(int, int?)>[];
    String? userAgent;
    String? referer;
    final client = MockClient.streaming((request, _) async {
      userAgent = request.headers['User-Agent'];
      referer = request.headers['Referer'];
      return http.StreamedResponse(
        Stream.fromIterable([List.filled(400, 1), List.filled(600, 2)]),
        200,
        contentLength: 1000,
        headers: {'content-type': 'video/mp4'},
      );
    });

    final file = await downloader(client).download(
      url,
      fileName: 'ig_ABC.mp4',
      headers: const {'Referer': 'https://www.instagram.com/'},
      onProgress: (r, t) => progress.add((r, t)),
    );

    expect(file.path, endsWith('ig_ABC.mp4.part'));
    expect(await file.length(), 1000);
    expect(progress, [(400, 1000), (1000, 1000)]);
    expect(userAgent, contains('Mozilla'));
    expect(referer, 'https://www.instagram.com/');
  });

  test('works when the server does not send a content length', () async {
    final progress = <int?>[];
    final file = await downloader(streaming([
      [1, 2, 3]
    ], withLength: false))
        .download(url, fileName: 'x.mp4', onProgress: (_, t) => progress.add(t));
    expect(await file.readAsBytes(), [1, 2, 3]);
    expect(progress, [null]);
  });

  test('HTTP errors become NetworkException', () async {
    expect(
      () => downloader(streaming([[]], status: 403)).download(url, fileName: 'x.mp4'),
      throwsA(isA<NetworkException>()
          .having((e) => e.message, 'message', contains('403'))),
    );
  });

  test('HTML responses are rejected as not a video', () async {
    expect(
      () => downloader(streaming([
        '<html>'.codeUnits
      ], type: 'text/html; charset=utf-8'))
          .download(url, fileName: 'x.mp4'),
      throwsA(isA<MediaNotFoundException>()),
    );
  });

  test('empty bodies are rejected and leave no partial file', () async {
    await expectLater(
      () => downloader(streaming([])).download(url, fileName: 'empty.mp4'),
      throwsA(isA<MediaNotFoundException>()),
    );
    expect(temp.listSync(), isEmpty);
  });

  test('connection failures become NetworkException', () async {
    final client = MockClient((_) async => throw const SocketException('offline'));
    expect(
      () => downloader(client).download(url, fileName: 'x.mp4'),
      throwsA(isA<NetworkException>()),
    );
  });

  test('a stream that breaks mid-way cleans up the partial file', () async {
    final controller = StreamController<List<int>>();
    final client = MockClient.streaming((request, _) async =>
        http.StreamedResponse(controller.stream, 200, contentLength: 100));
    final future = downloader(client).download(url, fileName: 'broken.mp4');
    controller.add(List.filled(10, 0));
    controller.addError(const SocketException('reset'));
    await controller.close();

    await expectLater(future, throwsA(isA<NetworkException>()));
    expect(temp.listSync(), isEmpty);
  });
}
