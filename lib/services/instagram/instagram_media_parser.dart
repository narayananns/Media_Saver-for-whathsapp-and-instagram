/// What an Instagram post turned out to be.
enum PostKind {
  /// A video with a downloadable URL.
  video,

  /// A video, but Instagram withholds the file from logged-out requests
  /// (the owner disabled sharing/embedding, common with licensed music).
  restrictedVideo,

  photo,

  /// A multi-photo post without any video.
  photoCarousel,

  /// Deleted, or from a private account.
  unavailable,

  unknown,
}

/// Finds the direct video URL inside any response Instagram returns for a
/// post: the GraphQL JSON, the `/embed/` page or the regular post page.
///
/// Instagram frequently nests JSON inside JavaScript strings, so the same
/// data can appear with zero, one or two levels of escaping. The parser
/// searches each level in turn.
class InstagramMediaParser {
  const InstagramMediaParser();

  static const String _jsonString = r'"((?:[^"\\]|\\.)+)"';

  static final List<RegExp> _jsonPatterns = [
    RegExp(r'"video_url"\s*:\s*' + _jsonString),
    RegExp(
      r'"video_versions"\s*:\s*\[\s*\{[^\[\]]*?"url"\s*:\s*' + _jsonString,
    ),
    RegExp(r'"contentUrl"\s*:\s*' + _jsonString),
  ];

  static final List<RegExp> _htmlPatterns = [
    RegExp(
      r'''<meta[^>]+property=["']og:video(?::secure_url|:url)?["'][^>]*content=["']([^"']+)["']''',
      caseSensitive: false,
    ),
    RegExp(
      r'''<meta[^>]+content=["']([^"']+)["'][^>]*property=["']og:video(?::secure_url|:url)?["']''',
      caseSensitive: false,
    ),
    RegExp(
      r'''<video[^>]+src=["']([^"']+)["']''',
      caseSensitive: false,
    ),
  ];

  static final RegExp _escape = RegExp(r'\\(u[0-9a-fA-F]{4}|[\s\S])');
  static const Set<String> _imageExtensions = {'.jpg', '.jpeg', '.png', '.webp', '.heic'};

  /// Returns the first plausible video URL in [body], or `null`.
  Uri? extractVideoUrl(String body) {
    var layer = body;
    for (var depth = 0; depth < 3; depth++) {
      for (final pattern in _jsonPatterns) {
        for (final match in pattern.allMatches(layer)) {
          final uri = _asVideoUri(_decodeHtml(unescapeJson(match[1]!)));
          if (uri != null) return uri;
        }
      }
      final next = unescapeJson(layer);
      if (next == layer) break;
      layer = next;
    }

    for (final pattern in _htmlPatterns) {
      for (final match in pattern.allMatches(body)) {
        final uri = _asVideoUri(_decodeHtml(match[1]!));
        if (uri != null) return uri;
      }
    }
    return null;
  }

  static final RegExp _unavailable = RegExp(
    r"may have been removed|isn.t available|is unavailable",
    caseSensitive: false,
  );

  static final RegExp _typename = RegExp(r'"__typename"\s*:\s*"(?:Graph|XDTGraph)(Video|Image|Sidecar)"');

  /// What kind of post [body] describes. Used to explain why no video URL
  /// could be found.
  PostKind classify(String body) {
    if (_unavailable.hasMatch(body)) return PostKind.unavailable;
    var layer = body;
    for (var depth = 0; depth < 3; depth++) {
      final types = _typename.allMatches(layer).map((m) => m[1]).toSet();
      final hasVideoFlag = layer.contains('"is_video":true');
      if (types.contains('Video') || hasVideoFlag) {
        return extractVideoUrl(body) != null ? PostKind.video : PostKind.restrictedVideo;
      }
      if (types.contains('Sidecar')) return PostKind.photoCarousel;
      if (types.contains('Image') || layer.contains('"is_video":false')) return PostKind.photo;
      final next = unescapeJson(layer);
      if (next == layer) break;
      layer = next;
    }
    // The logged-out embed of a single photo carries no JSON, only the image.
    if (body.contains('EmbeddedMediaImage') && !body.contains('EmbeddedMediaVideo')) {
      return PostKind.photo;
    }
    return PostKind.unknown;
  }

  static final RegExp _ownerJson = RegExp(
    r'"owner"\s*:\s*\{[^{}]*?"username"\s*:\s*"([A-Za-z0-9._]{1,30})"',
  );
  static final RegExp _ownerHtml = RegExp(
    r'''class=["'][^"']*UsernameText[^"']*["'][^>]*>\s*([A-Za-z0-9._]{1,30})\s*<''',
  );

  /// Returns the username of the account that posted the media, or `null`.
  String? extractUsername(String body) {
    var layer = body;
    for (var depth = 0; depth < 3; depth++) {
      final match = _ownerJson.firstMatch(layer);
      if (match != null) return match[1];
      final next = unescapeJson(layer);
      if (next == layer) break;
      layer = next;
    }
    return _ownerHtml.firstMatch(body)?[1];
  }

  /// Removes one level of JSON string escaping (`\/`, `\"`, `\u0026`, ...).
  static String unescapeJson(String input) {
    return input.replaceAllMapped(_escape, (m) {
      final token = m[1]!;
      if (token.length == 5 && token.startsWith('u')) {
        return String.fromCharCode(int.parse(token.substring(1), radix: 16));
      }
      return switch (token) {
        'n' => '\n',
        't' => '\t',
        'r' => '\r',
        _ => token,
      };
    });
  }

  static String _decodeHtml(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x2F;', '/')
      .replaceAll('&#x3D;', '=');

  static Uri? _asVideoUri(String candidate) {
    final uri = Uri.tryParse(candidate.trim());
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    final path = uri.path.toLowerCase();
    if (_imageExtensions.any(path.endsWith)) return null;
    return uri;
  }
}
