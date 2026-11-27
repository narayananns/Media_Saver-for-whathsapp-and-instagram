import 'package:gal/gal.dart';

import '../core/app_exception.dart';
import '../models/media.dart';

/// Copies a video or photo into the device's photo gallery.
abstract interface class GallerySaver {
  Future<void> save(String path, {required MediaKind kind, required String album});
}

/// [GallerySaver] backed by the `gal` plugin (MediaStore on Android,
/// Photos on iOS).
class GalGallerySaver implements GallerySaver {
  const GalGallerySaver();

  @override
  Future<void> save(String path, {required MediaKind kind, required String album}) async {
    if (!await Gal.hasAccess(toAlbum: true) &&
        !await Gal.requestAccess(toAlbum: true)) {
      throw PermissionDeniedException(
        'Gallery access was denied, so the ${kind.label.toLowerCase()} was kept only inside the app.',
      );
    }
    try {
      switch (kind) {
        case MediaKind.video:
          await Gal.putVideo(path, album: album);
        case MediaKind.photo:
          await Gal.putImage(path, album: album);
      }
    } on GalException catch (e) {
      throw StorageException(e.type.message);
    }
  }
}
