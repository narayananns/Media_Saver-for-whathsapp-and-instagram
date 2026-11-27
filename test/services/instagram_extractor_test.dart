import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/core/instagram_url.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';

const _videoUrl = 'https://scontent.cdninstagram.com/v/t50/reel.mp4?oh=1&oe=2';

String _graphQlVideo() => jsonEncode({
      'data': {
        'xdt_shortcode_media': {'is_video': true, 'video_url': _videoUrl},
      },
    });

String _ogPage() =>
    '<html><head><meta property="og:video" content="${_videoUrl.replaceAll('&', '&amp;')}"></head></html>';

InstagramUrl _link(String url) => InstagramUrl.tryParse(url)!;

void main() {
  final reel = _link('https://www.instagram.com/reel/C9abCd12/?igsh=xyz');

  // Shape of the real logged-out embed page: post data JSON inside a JS
  // string, i.e. escaped twice.
  String embedPage({String owner = 'natgeo'}) {
    final json = jsonEncode({
      'shortcode_media': {
        'owner': {'id': '1', 'username': owner},
        'video_url': _videoUrl,
      },
    });
    return '<script>s.handle({"contextJSON":${jsonEncode(json)}});</script>'
        '<a class="UsernameText">$owner</a>';
  }

  test('resolves via the embed page requested as an iframe, with the owner', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(embedPage(), 200);
    });

    final result = await InstagramExtractor(client: client).resolve(reel);

    expect(result.shortcode, 'C9abCd12');
    expect(result.videoUrl.toString(), _videoUrl);
    expect(result.username, 'natgeo');
    expect(captured.method, 'GET');
    expect(captured.url.path, '/p/C9abCd12/embed/captioned/');
    // Without these headers Instagram returns the logged-out shell.
    expect(captured.headers['Sec-Fetch-Dest'], 'iframe');
    expect(captured.headers['Sec-Fetch-Mode'], 'navigate');
    expect(captured.headers['Sec-Fetch-Site'], 'cross-site');
    expect(captured.headers['User-Agent'], contains('Mozilla'));
  });

  test('tries the plain embed, then GraphQL, when the captioned embed has no video',
      () async {
    final requests = <String>[];
    late http.Request graphQl;
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path == '/graphql/query') {
        graphQl = request;
        return http.Response(_graphQlVideo(), 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('<html>login</html>', 200);
    });

    final result = await InstagramExtractor(client: client).resolve(reel);

    expect(result.videoUrl.toString(), _videoUrl);
    expect(requests, [
      'GET /p/C9abCd12/embed/captioned/',
      'GET /p/C9abCd12/embed/',
      'POST /graphql/query',
    ]);
    expect(graphQl.headers['X-IG-App-ID'], isNotEmpty);
    expect(graphQl.bodyFields['doc_id'], isNotEmpty);
    expect(jsonDecode(graphQl.bodyFields['variables']!)['shortcode'], 'C9abCd12');
  });

  test('a blocked GraphQL (401 login required) does not hide an embed result',
      () async {
    final client = MockClient((request) async {
      if (request.url.path == '/graphql/query') {
        return http.Response('{"require_login":true,"status":"fail"}', 401);
      }
      if (request.url.path.endsWith('/embed/')) return http.Response(embedPage(owner: 'a.b_c'), 200);
      return http.Response('<html></html>', 200);
    });

    final result = await InstagramExtractor(client: client).resolve(reel);
    expect(result.username, 'a.b_c');
  });

  test('falls back to og:video on the post page', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/p/C9abCd12/') return http.Response(_ogPage(), 200);
      return http.Response('{"data":{"xdt_shortcode_media":null}}', 200);
    });

    final result = await InstagramExtractor(client: client).resolve(reel);
    expect(result.videoUrl.toString(), _videoUrl);
  });

  test('photo posts get a clear explanation', () async {
    final client = MockClient((_) async => http.Response(
        '{"data":{"xdt_shortcode_media":{"is_video":false}}}', 200));

    expect(
      () => InstagramExtractor(client: client).resolve(reel),
      throwsA(isA<MediaNotFoundException>()
          .having((e) => e.message, 'message', contains('This post is a photo'))),
    );
  });

  test('reports rate limiting when Instagram answers 429', () async {
    final client = MockClient((_) async => http.Response('', 429));
    expect(
      () => InstagramExtractor(client: client).resolve(reel),
      throwsA(isA<MediaNotFoundException>()
          .having((e) => e.message, 'message', contains('limiting'))),
    );
  });

  test('throws NetworkException when offline', () async {
    final client = MockClient((request) async {
      throw const SocketException('Failed host lookup');
    });
    expect(
      () => InstagramExtractor(client: client).resolve(reel),
      throwsA(isA<NetworkException>()),
    );
  });

  test('throws NetworkException on client errors', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection reset');
    });
    expect(
      () => InstagramExtractor(client: client).resolve(reel),
      throwsA(isA<NetworkException>()),
    );
  });

  test('throws NetworkException on timeout', () async {
    final client = MockClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response(_graphQlVideo(), 200);
    });
    expect(
      () => InstagramExtractor(
        client: client,
        timeout: const Duration(milliseconds: 20),
      ).resolve(reel),
      throwsA(isA<NetworkException>()),
    );
  });

  group('share links', () {
    final share = _link('https://www.instagram.com/share/reel/BAhG3xYzQ1/');

    test('are resolved to the real shortcode via the canonical link', () async {
      final requested = <String>[];
      final client = MockClient((request) async {
        requested.add(request.url.path);
        if (request.url.path.startsWith('/share/')) {
          return http.Response(
              '<link rel="canonical" href="https://www.instagram.com/reel/RealCode99/">', 200);
        }
        return http.Response(_graphQlVideo(), 200);
      });

      final result = await InstagramExtractor(client: client).resolve(share);

      expect(result.shortcode, 'RealCode99');
      expect(requested.first, '/share/reel/BAhG3xYzQ1/');
    });

    test('that cannot be resolved give a helpful error', () async {
      final client = MockClient((_) async => http.Response('<html></html>', 200));
      expect(
        () => InstagramExtractor(client: client).resolve(share),
        throwsA(isA<MediaNotFoundException>()
            .having((e) => e.message, 'message', contains('Copy link'))),
      );
    });
  });
}
