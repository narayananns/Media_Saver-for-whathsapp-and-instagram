import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/app_exception.dart';
import '../../core/instagram_url.dart';
import 'instagram_media_parser.dart';

/// The direct, downloadable video behind an Instagram post.
class ResolvedInstagramVideo {
  const ResolvedInstagramVideo({
    required this.shortcode,
    required this.videoUrl,
    this.username,
  });

  final String shortcode;
  final Uri videoUrl;

  /// Account that posted the video, when Instagram exposes it.
  final String? username;
}

/// Resolves a public Instagram post/reel link to its video file URL, talking
/// to instagram.com directly from the device (no backend involved).
///
/// Instagram offers no official public download API, so several public
/// endpoints are tried in order. Only public posts can be resolved.
///
/// The embed page is the one that works without a login: Instagram serves
/// the full post data (including the video URL) only when the request looks
/// like a page embedding the post in an `<iframe>`. Without those `Sec-Fetch`
/// headers the same URL returns the logged-out app shell with no media.
class InstagramExtractor {
  InstagramExtractor({
    http.Client? client,
    this._parser = const InstagramMediaParser(),
    this._timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final InstagramMediaParser _parser;
  final Duration _timeout;

  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  // Public web-app identifiers used by instagram.com itself.
  static const String _appId = '936619743392459';
  static const String _postQueryDocId = '8845758582119845';

  static const Map<String, String> _browserHeaders = {
    'User-Agent': userAgent,
    'Accept-Language': 'en-US,en;q=0.9',
    'Accept': 'text/html,application/json;q=0.9,*/*;q=0.8',
  };

  Future<ResolvedInstagramVideo> resolve(InstagramUrl link) async {
    final shortcode =
        link.isShareLink ? await _resolveShareLink(link) : link.shortcode;

    final strategies = <Future<String> Function(String)>[
      (code) => _fetchEmbed(code, captioned: true),
      (code) => _fetchEmbed(code, captioned: false),
      _fetchGraphQl,
      _fetchPostPage,
    ];

    var reachedInstagram = false;
    var rateLimited = false;
    var postKind = PostKind.unknown;
    for (final fetch in strategies) {
      try {
        final body = await fetch(shortcode);
        reachedInstagram = true;
        if (postKind == PostKind.unknown) postKind = _parser.classify(body);
        final url = _parser.extractVideoUrl(body);
        if (url != null) {
          return ResolvedInstagramVideo(
            shortcode: shortcode,
            videoUrl: url,
            username: _parser.extractUsername(body),
          );
        }
      } on _HttpStatusException catch (e) {
        reachedInstagram = true;
        if (e.statusCode == 429) rateLimited = true;
      } on _ConnectionException {
        // Try the next endpoint; decide below whether we were offline.
      }
    }

    if (!reachedInstagram) {
      throw const NetworkException(
        'Could not reach Instagram. Check your internet connection and try again.',
      );
    }
    throw MediaNotFoundException(switch (postKind) {
      PostKind.photo => 'This post is a photo, not a video. Only videos can be downloaded.',
      PostKind.photoCarousel =>
        'This post only contains photos. Only videos can be downloaded.',
      PostKind.restrictedVideo =>
        "The owner doesn't allow this reel to be shared outside Instagram "
            '(common for reels with licensed music), so Instagram only plays it '
            'in its own app and it cannot be downloaded without an Instagram login.',
      PostKind.unavailable =>
        'This post is not available. It may have been deleted, or the account is private.',
      _ when rateLimited =>
        'Instagram is limiting requests right now. Please try again in a few minutes.',
      _ => "Couldn't find a video in this post. It may be private or deleted.",
    });
  }

  Future<String> _fetchGraphQl(String shortcode) {
    final request = http.Request(
      'POST',
      Uri.https('www.instagram.com', '/graphql/query'),
    )
      ..headers.addAll({
        ..._browserHeaders,
        'Content-Type': 'application/x-www-form-urlencoded',
        'X-IG-App-ID': _appId,
        'X-FB-Friendly-Name': 'PolarisPostActionLoadPostQueryQuery',
        'Referer': 'https://www.instagram.com/p/$shortcode/',
      })
      ..bodyFields = {
        'variables': jsonEncode({
          'shortcode': shortcode,
          'fetch_tagged_user_count': null,
          'hoisted_comment_id': null,
          'hoisted_reply_id': null,
        }),
        'doc_id': _postQueryDocId,
      };
    return _send(request).then((r) => r.body);
  }

  static const Map<String, String> _iframeHeaders = {
    'Sec-Fetch-Dest': 'iframe',
    'Sec-Fetch-Mode': 'navigate',
    'Sec-Fetch-Site': 'cross-site',
    'Upgrade-Insecure-Requests': '1',
  };

  Future<String> _fetchEmbed(String shortcode, {required bool captioned}) {
    final path = captioned ? '/p/$shortcode/embed/captioned/' : '/p/$shortcode/embed/';
    final request = http.Request('GET', Uri.https('www.instagram.com', path))
      ..headers.addAll({..._browserHeaders, ..._iframeHeaders});
    return _send(request).then((r) => r.body);
  }

  Future<String> _fetchPostPage(String shortcode) =>
      _get(Uri.https('www.instagram.com', '/p/$shortcode/'));

  /// `instagram.com/share/...` links redirect to the real post URL.
  Future<String> _resolveShareLink(InstagramUrl link) async {
    try {
      final response = await _send(
        http.Request('GET', link.original)..headers.addAll(_browserHeaders),
      );
      final candidates = <String>[
        if (response.finalUrl != null) response.finalUrl.toString(),
        ..._canonicalLinks(response.body),
      ];
      for (final candidate in candidates) {
        final parsed = InstagramUrl.tryParse(candidate);
        if (parsed != null && !parsed.isShareLink) return parsed.shortcode;
      }
    } on _HttpStatusException {
      // Fall through to the error below.
    } on _ConnectionException {
      throw const NetworkException(
        'Could not reach Instagram. Check your internet connection and try again.',
      );
    }
    throw const MediaNotFoundException(
      'Could not open this share link. Open the post in Instagram, tap Share → Copy link, and paste that link.',
    );
  }

  static final RegExp _canonical = RegExp(
    r'''<(?:link[^>]+rel=["']canonical["'][^>]*href|meta[^>]+property=["']og:url["'][^>]*content)=["']([^"']+)["']''',
    caseSensitive: false,
  );

  Iterable<String> _canonicalLinks(String html) =>
      _canonical.allMatches(html).map((m) => m[1]!.replaceAll('&amp;', '&'));

  Future<String> _get(Uri uri) =>
      _send(http.Request('GET', uri)..headers.addAll(_browserHeaders))
          .then((r) => r.body);

  Future<_Response> _send(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      final body = await streamed.stream.bytesToString().timeout(_timeout);
      if (streamed.statusCode != 200) {
        throw _HttpStatusException(streamed.statusCode);
      }
      final finalUrl = switch (streamed) {
        http.BaseResponseWithUrl(:final url) => url,
        _ => null,
      };
      return _Response(body, finalUrl);
    } on TimeoutException {
      throw const _ConnectionException();
    } on SocketException {
      throw const _ConnectionException();
    } on http.ClientException {
      throw const _ConnectionException();
    }
  }
}

class _Response {
  const _Response(this.body, this.finalUrl);

  final String body;
  final Uri? finalUrl;
}

class _HttpStatusException implements Exception {
  const _HttpStatusException(this.statusCode);

  final int statusCode;
}

class _ConnectionException implements Exception {
  const _ConnectionException();
}
