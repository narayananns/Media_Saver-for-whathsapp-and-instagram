/// The kind of Instagram link that was entered.
enum InstagramLinkKind { post, reel, tv, share }

/// A validated Instagram link pointing at a single post, reel or IGTV video.
///
/// Accepted shapes (scheme and `www.`/`m.` prefix are optional):
///   instagram.com/p/{code}
///   instagram.com/reel/{code}   (also /reels/)
///   instagram.com/tv/{code}
///   instagram.com/{username}/p/{code}   (and /reel/)
///   instagram.com/share/{code}          (also /share/p/ and /share/reel/)
/// Query strings such as `?igsh=...` and fragments are ignored.
class InstagramUrl {
  const InstagramUrl._({
    required this.kind,
    required this.shortcode,
    required this.original,
  });

  final InstagramLinkKind kind;

  /// The post identifier. For [InstagramLinkKind.share] links this is the
  /// share token, which must be resolved to the real shortcode first.
  final String shortcode;

  /// The normalized URI the user entered (always https).
  final Uri original;

  bool get isShareLink => kind == InstagramLinkKind.share;

  /// Canonical public URL of the post.
  Uri get canonicalUri => isShareLink
      ? original
      : Uri.https('www.instagram.com', '/p/$shortcode/');

  static final RegExp _host = RegExp(r'^(?:www\.|m\.)?instagram\.com$');
  static final RegExp _code = RegExp(r'^[A-Za-z0-9_-]{5,64}$');
  static final RegExp _username = RegExp(r'^[A-Za-z0-9_.]{1,30}$');
  static final RegExp _slug = RegExp(r'^[\p{L}\p{N}_.%-]{1,200}$', unicode: true);
  static const Map<String, InstagramLinkKind> _kinds = {
    'p': InstagramLinkKind.post,
    'reel': InstagramLinkKind.reel,
    'reels': InstagramLinkKind.reel,
    'tv': InstagramLinkKind.tv,
  };

  /// Returns a user-facing error message, or `null` when [input] is valid.
  /// Designed to be used directly as a `TextFormField.validator`.
  static String? validate(String? input) {
    final text = input?.trim() ?? '';
    if (text.isEmpty) return 'Please paste an Instagram link';
    final uri = _toHttpUri(text);
    if (uri == null) return 'Enter a valid URL';
    if (!_host.hasMatch(uri.host)) return 'Only Instagram links are supported';
    if (tryParse(text) == null) {
      return 'Link must point to a post, reel or IGTV video';
    }
    return null;
  }

  /// Parses [input], returning `null` if it is not a supported link.
  static InstagramUrl? tryParse(String? input) {
    final text = input?.trim() ?? '';
    final uri = _toHttpUri(text);
    if (uri == null || !_host.hasMatch(uri.host)) return null;

    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return null;

    InstagramLinkKind? kind;
    String? code;

    if (segments.first == 'share') {
      kind = InstagramLinkKind.share;
      if (segments.length == 2) {
        code = segments[1];
      } else if (segments.length == 3 && _kinds.containsKey(segments[1])) {
        code = segments[2];
      }
    } else {
      // [username/]kind/code[/title-slug]; Instagram adds a readable slug
      // to some shared links, e.g. /reel/DNPiAOasPaQ/shaman-official-trailer/.
      final kindIndex = _kinds.containsKey(segments[0])
          ? 0
          : (segments.length > 1 && _username.hasMatch(segments[0]) && _kinds.containsKey(segments[1]))
              ? 1
              : -1;
      if (kindIndex >= 0 && segments.length > kindIndex + 1) {
        final extra = segments.sublist(kindIndex + 2);
        if (extra.isEmpty || (extra.length == 1 && _slug.hasMatch(extra.single))) {
          kind = _kinds[segments[kindIndex]];
          code = segments[kindIndex + 1];
        }
      }
    }

    if (kind == null || code == null || !_code.hasMatch(code)) return null;

    return InstagramUrl._(
      kind: kind,
      shortcode: code,
      original: Uri(scheme: 'https', host: uri.host, path: uri.path),
    );
  }

  static Uri? _toHttpUri(String text) {
    if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
    final withScheme = text.contains('://') ? text : 'https://$text';
    final uri = Uri.tryParse(withScheme);
    if (uri == null) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    if (uri.host.isEmpty || !uri.host.contains('.')) return null;
    return uri;
  }

  @override
  String toString() => 'InstagramUrl($kind, $shortcode)';
}
