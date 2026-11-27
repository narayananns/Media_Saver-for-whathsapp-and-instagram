import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/app_exception.dart';
import '../models/media.dart';
import 'gallery_saver.dart';

/// Outcome of saving a video or photo: it is always stored in the app collection;
/// copying it to the device gallery can fail independently.
class SaveResult {
  const SaveResult({required this.media, this.galleryError});

  final SavedMedia media;

  /// `null` when the gallery copy succeeded.
  final String? galleryError;

  bool get savedToGallery => galleryError == null;
}

/// The in-app collections: one folder per [MediaSource] on the device,
/// with every saved file also exported to a matching gallery album.
class MediaLibrary extends ChangeNotifier {
  MediaLibrary({required this._rootDirectory, required this._gallerySaver});

  final Future<Directory> Function() _rootDirectory;
  final GallerySaver _gallerySaver;

  final Map<MediaSource, List<SavedMedia>> _items = {
    for (final source in MediaSource.values) source: const [],
  };
  final Set<MediaSource> _loaded = {};

  /// Saved videos and photos for [source], newest first.
  List<SavedMedia> items(MediaSource source) => _items[source]!;

  bool isLoaded(MediaSource source) => _loaded.contains(source);

  bool containsName(MediaSource source, String fileName) =>
      _items[source]!.any((m) => m.name == fileName);

  Future<Directory> directoryFor(MediaSource source) async {
    final root = await _rootDirectory();
    final dir = Directory(p.join(root.path, source.folderName));
    await dir.create(recursive: true);
    return dir;
  }

  /// Re-reads the collection folder for [source] from disk.
  Future<void> refresh(MediaSource source) async {
    final dir = await directoryFor(source);
    final media = <SavedMedia>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || mediaKindOf(entity.path) == null) continue;
      final stat = await entity.stat();
      media.add(SavedMedia(
        file: entity,
        source: source,
        sizeBytes: stat.size,
        modified: stat.modified,
      ));
    }
    media.sort((a, b) => b.modified.compareTo(a.modified));
    _items[source] = List.unmodifiable(media);
    _loaded.add(source);
    notifyListeners();
  }

  Future<bool> exists(MediaSource source, String fileName) async {
    final dir = await directoryFor(source);
    return File(p.join(dir.path, fileName)).exists();
  }

  /// The saved file in [source] whose file name matches [test], if any.
  Future<SavedMedia?> findWhere(
    MediaSource source,
    bool Function(String name) test,
  ) async {
    if (!isLoaded(source)) await refresh(source);
    for (final media in _items[source]!) {
      if (test(media.name)) return media;
    }
    return null;
  }

  /// Stores [input] in the [source] collection as [fileName] and exports it
  /// to the gallery. With [move] the input file is consumed (used for
  /// temporary downloads); otherwise it is copied (used for statuses).
  Future<SaveResult> save(
    File input,
    MediaSource source, {
    required String fileName,
    bool move = false,
  }) async {
    final dir = await directoryFor(source);
    final target = p.join(dir.path, fileName);

    final File saved;
    try {
      if (move) {
        saved = await _move(input, target);
      } else {
        saved = await input.copy(target);
      }
    } on FileSystemException catch (e) {
      throw StorageException('Could not save the file: ${e.message}');
    }

    String? galleryError;
    try {
      await _gallerySaver.save(
        saved.path,
        kind: mediaKindOf(saved.path) ?? MediaKind.video,
        album: source.galleryAlbum,
      );
    } on AppException catch (e) {
      galleryError = e.message;
    } catch (_) {
      galleryError = 'Could not add it to your gallery.';
    }

    await refresh(source);
    final media = _items[source]!.firstWhere(
      (m) => p.equals(m.file.path, saved.path),
    );
    return SaveResult(media: media, galleryError: galleryError);
  }

  /// Removes a video or photo from the in-app collection. The gallery copy is kept.
  Future<void> delete(SavedMedia media) async {
    try {
      if (await media.file.exists()) await media.file.delete();
    } on FileSystemException catch (e) {
      throw StorageException('Could not delete the file: ${e.message}');
    }
    await refresh(media.source);
  }

  static Future<File> _move(File input, String target) async {
    try {
      return await input.rename(target);
    } on FileSystemException {
      // Rename fails across file systems; fall back to copy + delete.
      final copy = await input.copy(target);
      await input.delete();
      return copy;
    }
  }
}
