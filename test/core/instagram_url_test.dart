import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/instagram_url.dart';

void main() {
  group('InstagramUrl.tryParse accepts', () {
    const cases = <String, (InstagramLinkKind, String)>{
      'https://www.instagram.com/p/CxYz123AbC/': (InstagramLinkKind.post, 'CxYz123AbC'),
      'https://instagram.com/p/CxYz123AbC': (InstagramLinkKind.post, 'CxYz123AbC'),
      'http://m.instagram.com/p/CxYz123AbC/': (InstagramLinkKind.post, 'CxYz123AbC'),
      'www.instagram.com/reel/C9-ab_Cd12/': (InstagramLinkKind.reel, 'C9-ab_Cd12'),
      'instagram.com/reels/C9abCd12/': (InstagramLinkKind.reel, 'C9abCd12'),
      'https://www.instagram.com/tv/B1234567/': (InstagramLinkKind.tv, 'B1234567'),
      'https://www.instagram.com/reel/C9abCd12/?igsh=MWQ1ZGUxMzBkMA==':
          (InstagramLinkKind.reel, 'C9abCd12'),
      'https://www.instagram.com/p/CxYz123AbC/?utm_source=ig_web_copy_link#top':
          (InstagramLinkKind.post, 'CxYz123AbC'),
      'https://www.instagram.com/some.user_1/reel/C9abCd12/':
          (InstagramLinkKind.reel, 'C9abCd12'),
      'https://www.instagram.com/share/BAhG3xYzQ1/': (InstagramLinkKind.share, 'BAhG3xYzQ1'),
      'https://www.instagram.com/share/reel/BAhG3xYzQ1/':
          (InstagramLinkKind.share, 'BAhG3xYzQ1'),
      '  https://WWW.INSTAGRAM.COM/p/CxYz123AbC/  ': (InstagramLinkKind.post, 'CxYz123AbC'),
    };

    cases.forEach((input, expected) {
      test(input.trim(), () {
        final link = InstagramUrl.tryParse(input);
        expect(link, isNotNull);
        expect(link!.kind, expected.$1);
        expect(link.shortcode, expected.$2);
        expect(InstagramUrl.validate(input), isNull);
      });
    });
  });

  group('InstagramUrl.tryParse rejects', () {
    const invalid = [
      null,
      '',
      '   ',
      'hello world',
      'not a url',
      'https://www.instagram.com/',
      'https://www.instagram.com/someuser/',
      'https://www.instagram.com/stories/someuser/3141592653589793/',
      'https://www.instagram.com/explore/tags/flutter/',
      'https://www.instagram.com/p/',
      'https://www.instagram.com/p/abc/', // shortcode too short
      'https://www.instagram.com/p/CxYz123AbC/extra/segments/here',
      'https://www.instagram.com/p/Cx\$Yz!23/',
      'https://instagram.com.evil.com/p/CxYz123AbC/',
      'https://evilinstagram.com/p/CxYz123AbC/',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      'ftp://www.instagram.com/p/CxYz123AbC/',
      'https://www.instagram.com/p/CxYz 123AbC/',
    ];
    for (final input in invalid) {
      test('"$input"', () {
        expect(InstagramUrl.tryParse(input), isNull);
        expect(InstagramUrl.validate(input), isNotNull);
      });
    }
  });

  group('InstagramUrl.validate messages', () {
    test('empty input asks for a link', () {
      expect(InstagramUrl.validate(''), 'Please paste an Instagram link');
      expect(InstagramUrl.validate(null), 'Please paste an Instagram link');
    });

    test('garbage text is not a URL', () {
      expect(InstagramUrl.validate('just some text'), 'Enter a valid URL');
      expect(InstagramUrl.validate('instagram'), 'Enter a valid URL');
    });

    test('other websites are rejected', () {
      expect(InstagramUrl.validate('https://facebook.com/watch/123'),
          'Only Instagram links are supported');
    });

    test('instagram links that are not posts are rejected', () {
      expect(InstagramUrl.validate('https://www.instagram.com/natgeo/'),
          'Link must point to a post, reel or IGTV video');
    });
  });

  test('canonicalUri strips tracking parameters and uses /p/', () {
    final link = InstagramUrl.tryParse(
        'instagram.com/reel/C9abCd12/?igsh=abc&utm_source=x')!;
    expect(link.canonicalUri.toString(), 'https://www.instagram.com/p/C9abCd12/');
    expect(link.original.hasQuery, isFalse);
    expect(link.original.scheme, 'https');
  });

  test('share links keep their original URL as canonical', () {
    final link = InstagramUrl.tryParse('https://www.instagram.com/share/BAhG3xYzQ1/')!;
    expect(link.isShareLink, isTrue);
    expect(link.canonicalUri.toString(), 'https://www.instagram.com/share/BAhG3xYzQ1/');
  });
}
