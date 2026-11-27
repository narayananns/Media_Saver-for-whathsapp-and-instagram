import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/services/instagram/instagram_media_parser.dart';

void main() {
  const parser = InstagramMediaParser();
  const expected =
      'https://scontent.cdninstagram.com/v/t50/video.mp4?_nc_ht=abc&oh=123&oe=456';

  test('reads og:video meta tag and decodes HTML entities', () {
    const html = '<html><head>'
        '<meta property="og:image" content="https://scontent.cdninstagram.com/img.jpg" />'
        '<meta property="og:video" content="https://scontent.cdninstagram.com/v/t50/video.mp4?_nc_ht=abc&amp;oh=123&amp;oe=456" />'
        '</head></html>';
    expect(parser.extractVideoUrl(html).toString(), expected);
  });

  test('reads og:video:secure_url with content before property', () {
    const html =
        "<meta content='https://scontent.cdninstagram.com/v/t50/video.mp4?_nc_ht=abc&amp;oh=123&amp;oe=456' property='og:video:secure_url'>";
    expect(parser.extractVideoUrl(html).toString(), expected);
  });

  test('reads video_url from GraphQL JSON', () {
    const json = '{"data":{"xdt_shortcode_media":{"__typename":"XDTGraphVideo",'
        '"is_video":true,"video_url":"https:\\/\\/scontent.cdninstagram.com\\/v\\/t50\\/video.mp4?_nc_ht=abc\\u0026oh=123\\u0026oe=456"}}}';
    expect(parser.extractVideoUrl(json).toString(), expected);
  });

  test('reads video_url that is double escaped inside a script string', () {
    const embed = r'<script>window.__additionalDataLoaded("extra",'
        r'{"contextJSON":"{\"context\":{\"media\":{\"video_url\":\"https:\\\/\\\/scontent.cdninstagram.com\\\/v\\\/t50\\\/video.mp4?_nc_ht=abc\\u0026oh=123\\u0026oe=456\"}}}"});</script>';
    expect(parser.extractVideoUrl(embed).toString(), expected);
  });

  test('reads the first entry of video_versions', () {
    const json = '{"items":[{"video_versions":[{"type":101,"width":720,"height":1280,'
        '"url":"https:\\/\\/scontent.cdninstagram.com\\/v\\/t50\\/video.mp4?_nc_ht=abc\\u0026oh=123\\u0026oe=456",'
        '"id":"1"},{"type":102,"url":"https:\\/\\/other.example\\/low.mp4"}]}]}';
    expect(parser.extractVideoUrl(json).toString(), expected);
  });

  test('falls back to a <video src> tag', () {
    const html = '<div><video class="x" src="https://scontent.cdninstagram.com/v/t50/video.mp4?_nc_ht=abc&amp;oh=123&amp;oe=456" playsinline></video></div>';
    expect(parser.extractVideoUrl(html).toString(), expected);
  });

  test('ignores image contentUrl values', () {
    const json = '{"@type":"ImageObject","contentUrl":"https:\\/\\/scontent.cdninstagram.com\\/photo.jpg"}';
    expect(parser.extractVideoUrl(json), isNull);
  });

  test('returns null for photo-only posts and login pages', () {
    expect(
      parser.extractVideoUrl('{"data":{"xdt_shortcode_media":{"is_video":false,'
          '"display_url":"https://scontent.cdninstagram.com/p.jpg"}}}'),
      isNull,
    );
    expect(parser.extractVideoUrl('<html><title>Login • Instagram</title></html>'), isNull);
    expect(parser.extractVideoUrl(''), isNull);
  });

  test('ignores non-http values', () {
    expect(parser.extractVideoUrl('{"video_url":"javascript:alert(1)"}'), isNull);
    expect(parser.extractVideoUrl('{"video_url":"/relative/path.mp4"}'), isNull);
  });

  group('extractUsername', () {
    test('reads the owner from GraphQL JSON', () {
      expect(
        parser.extractUsername('{"shortcode_media":{"owner":{"id":"1","username":"natgeo"},'
            '"video_url":"https://x.com/v.mp4"}}'),
        'natgeo',
      );
    });

    test('reads the owner from double-escaped embed data', () {
      const embed = r'{"contextJSON":"{\"owner\":{\"id\":\"9\",\"username\":\"paige_tingey\"}}"}';
      expect(parser.extractUsername(embed), 'paige_tingey');
    });

    test('falls back to the embed header link', () {
      expect(parser.extractUsername('<a class="Username UsernameText" href="#"> nat.geo </a>'),
          'nat.geo');
    });

    test('returns null when the owner is unknown', () {
      expect(parser.extractUsername('<html>login</html>'), isNull);
      expect(parser.extractUsername('{"owner":{"username":"has space"}}'), isNull);
    });
  });

  test('unescapeJson handles unicode, slashes and quotes', () {
    expect(InstagramMediaParser.unescapeJson(r'a\/b\u0026c\"d\\e'), r'a/b&c"d\e');
  });
}
