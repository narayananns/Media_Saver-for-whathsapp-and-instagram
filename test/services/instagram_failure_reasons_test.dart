import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/core/instagram_url.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/services/instagram/instagram_media_parser.dart';

/// Shapes of the logged-out embed page for each kind of post, reduced from
/// real responses (Sep 2026).
String _embedData(Map<String, Object?> media) =>
    '<script>s.handle({"contextJSON":${jsonEncode(jsonEncode({'context': {'media': media}}))}});</script>';

final _playableReel = _embedData({
  '__typename': 'GraphVideo',
  'is_video': true,
  'product_type': 'clips',
  'video_url': 'https://scontent.cdninstagram.com/v/reel.mp4',
  'owner': {'username': 'rottentomatoes'},
});

// Owner disabled sharing (typical for licensed music): the post is a video,
// but no file URL, and the embed only offers "Watch on Instagram".
final _restrictedReel = '${_embedData({
  '__typename': 'GraphVideo',
  'is_video': true,
  'product_type': 'clips',
  'owner': {'username': 'tejasvarmaofficial_'},
})}<a class="WatchOnInstagram">Watch on Instagram</a>';

final _photoCarousel = _embedData({
  '__typename': 'GraphSidecar',
  'is_video': false,
  'edge_sidecar_to_children': {
    'edges': [
      {'node': {'__typename': 'GraphImage', 'is_video': false}},
      {'node': {'__typename': 'GraphImage', 'is_video': false}},
    ],
  },
});

// A single photo embeds as plain HTML without any JSON data.
const _singlePhoto = '<div class="Embed"><div class="EmbeddedMedia">'
    '<img class="EmbeddedMediaImage" src="https://scontent.cdninstagram.com/p.jpg"></div></div>';

const _removed = '<div class="Embed">Sorry, this post may have been removed.</div>';

void main() {
  const parser = InstagramMediaParser();

  group('classify', () {
    test('playable reel', () => expect(parser.classify(_playableReel), PostKind.video));
    test('reel withheld by Instagram',
        () => expect(parser.classify(_restrictedReel), PostKind.restrictedVideo));
    test('photo carousel', () => expect(parser.classify(_photoCarousel), PostKind.photoCarousel));
    test('single photo', () => expect(parser.classify(_singlePhoto), PostKind.photo));
    test('deleted or private', () => expect(parser.classify(_removed), PostKind.unavailable));
    test('login page', () => expect(parser.classify('<html>login</html>'), PostKind.unknown));

    test('a carousel that contains a video is downloadable', () {
      final mixed = _embedData({
        '__typename': 'GraphSidecar',
        'edge_sidecar_to_children': {
          'edges': [
            {'node': {'__typename': 'GraphImage', 'is_video': false}},
            {
              'node': {
                '__typename': 'GraphVideo',
                'is_video': true,
                'video_url': 'https://scontent.cdninstagram.com/v/clip.mp4',
              },
            },
          ],
        },
      });
      expect(parser.classify(mixed), PostKind.video);
      expect(parser.extractVideoUrl(mixed).toString(), 'https://scontent.cdninstagram.com/v/clip.mp4');
    });
  });

  group('the error message explains why nothing was downloaded', () {
    Future<Object?> resolveWith(String embed) async {
      final client = MockClient((request) async {
        if (request.url.path.contains('/embed')) return http.Response(embed, 200);
        if (request.url.path == '/graphql/query') {
          return http.Response('{"require_login":true,"status":"fail"}', 401);
        }
        return http.Response('<html>login</html>', 200);
      });
      try {
        await InstagramExtractor(client: client)
            .resolve(InstagramUrl.tryParse('https://www.instagram.com/reel/C9abCd12/')!);
        return null;
      } catch (e) {
        return e;
      }
    }

    Matcher failsWith(String text) =>
        isA<MediaNotFoundException>().having((e) => e.message, 'message', contains(text));

    test('reel withheld by the owner', () async {
      expect(await resolveWith(_restrictedReel), failsWith("doesn't allow this reel"));
    });
    test('single photo', () async {
      expect(await resolveWith(_singlePhoto), failsWith('This post is a photo'));
    });
    test('photo carousel', () async {
      expect(await resolveWith(_photoCarousel), failsWith('only contains photos'));
    });
    test('deleted or private', () async {
      expect(await resolveWith(_removed), failsWith('not available'));
    });
    test('unknown reason', () async {
      expect(await resolveWith('<html>login</html>'), failsWith('private or deleted'));
    });
    test('playable reel resolves', () async {
      expect(await resolveWith(_playableReel), isNull);
    });
  });

  group('links with a title slug after the code', () {
    test('are accepted', () {
      for (final url in [
        'https://www.instagram.com/reel/DNPiAOasPaQ/shaman-official-trailer-2025/',
        'https://www.instagram.com/reel/DNYDw2jpPu0/-the-most-awaited-bhutanese-horror-movie/',
        'https://www.instagram.com/some.user/reel/DNPiAOasPaQ/shaman-trailer/?igsh=x',
      ]) {
        final link = InstagramUrl.tryParse(url);
        expect(link, isNotNull, reason: url);
        expect(InstagramUrl.validate(url), isNull, reason: url);
      }
      expect(
        InstagramUrl.tryParse(
                'https://www.instagram.com/reel/DNPiAOasPaQ/shaman-official-trailer-2025/')!
            .shortcode,
        'DNPiAOasPaQ',
      );
    });

    test('but deeper paths are still rejected', () {
      expect(InstagramUrl.tryParse('https://www.instagram.com/reel/DNPiAOasPaQ/a/b/'), isNull);
      expect(InstagramUrl.tryParse('https://www.instagram.com/reel/DNPiAOasPaQ/a b/'), isNull);
    });

    test('share links with the stkn parameter are accepted', () {
      final link = InstagramUrl.tryParse(
          'https://www.instagram.com/reel/DPUkrKzjYz/?stkn=ZGp5YjUzZHQyOWNx');
      expect(link?.shortcode, 'DPUkrKzjYz');
    });
  });
}
