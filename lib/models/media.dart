import 'dart:io';

import 'package:path/path.dart' as p;

/// Where a saved file came from. Each source has its own in-app collection
/// folder and its own album in the device gallery.
enum MediaSource {
  instagram('Instagram', 'instagram'),
  whatsapp('WhatsApp', 'whatsapp');

  const MediaSource(this.label, this.folderName);

  final String label;
  final String folderName;

  String get galleryAlbum => 'Media Saver $label';
}

enum MediaKind {
  video('Video'),
  photo('Photo');

  const MediaKind(this.label);

  final String label;
}

const Set<String> videoExtensions = {'.mp4', '.3gp', '.mkv', '.webm', '.mov'};
const Set<String> photoExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

bool isVideoPath(String path) =>
    videoExtensions.contains(p.extension(path).toLowerCase());

bool isPhotoPath(String path) =>
    photoExtensions.contains(p.extension(path).toLowerCase());

/// The kind of media at [path], or `null` for anything else (`.nomedia`,
/// temporary files, ...).
MediaKind? mediaKindOf(String path) => isVideoPath(path)
    ? MediaKind.video
    : isPhotoPath(path)
        ? MediaKind.photo
        : null;

/// A video or photo stored in one of the app's collections.
class SavedMedia {
  const SavedMedia({
    required this.file,
    required this.source,
    required this.sizeBytes,
    required this.modified,
  });

  final File file;
  final MediaSource source;
  final int sizeBytes;
  final DateTime modified;

  String get name => p.basename(file.path);

  MediaKind get kind => mediaKindOf(file.path) ?? MediaKind.video;

  static final RegExp _instagramName =
      RegExp(r'^ig_([A-Za-z0-9_-]{5,64})(?:@([A-Za-z0-9._]{1,30}))?\.\w+$');

  /// Instagram account the video came from, when it was known at download
  /// time (encoded in the file name as `ig_<shortcode>@<username>.mp4`).
  String? get instagramUsername => source == MediaSource.instagram
      ? _instagramName.firstMatch(name)?.group(2)
      : null;

  /// Shortcode of the Instagram post this video was downloaded from.
  String? get instagramShortcode => source == MediaSource.instagram
      ? _instagramName.firstMatch(name)?.group(1)
      : null;

  /// Public link to the original Instagram post, if known.
  Uri? get instagramPostUri {
    final code = instagramShortcode;
    return code == null ? null : Uri.https('www.instagram.com', '/p/$code/');
  }

  /// Title shown in the collection grid.
  String get displayTitle {
    final username = instagramUsername;
    return username != null ? '@$username' : name;
  }
}

/// A photo or video status WhatsApp stored on the device after the user
/// viewed it.
class WhatsAppStatus {
  WhatsAppStatus({
    required this.file,
    required this.sizeBytes,
    required this.modified,
    DateTime? seenAt,
  }) : seenAt = seenAt ?? modified;

  final File file;
  final int sizeBytes;

  /// File modification time as set by WhatsApp. WhatsApp may keep the
  /// original post time here, even when a status is downloaded again.
  final DateTime modified;

  /// When the file actually landed on this device: the later of the
  /// modification and the change/creation time. A status that is watched
  /// again after WhatsApp deleted it gets a fresh [seenAt], so it is listed
  /// at the top.
  final DateTime seenAt;

  String get name => p.basename(file.path);

  MediaKind get kind => mediaKindOf(file.path) ?? MediaKind.video;

  /// File name used when the status is copied into the WhatsApp collection.
  String get savedFileName => 'wa_$name';
}
