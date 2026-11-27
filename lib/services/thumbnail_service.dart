import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Produces a preview image for a local video file.
abstract interface class ThumbnailService {
  /// Returns a JPEG preview of [video], or `null` if none can be made.
  Future<File?> thumbnailFor(File video, {required int sizeBytes, required DateTime modified});
}

/// Signature of the native frame grabber, injectable for tests.
typedef FrameGrabber = Future<bool> Function(String videoPath, String imagePath, int size);

/// [ThumbnailService] that grabs a frame with the platform's native decoder
/// (MediaMetadataRetriever on Android, AVAssetImageGenerator on iOS).
///
/// * Thumbnails are cached on disk, keyed by path + size + modification
///   time, so each video is decoded once, even across app restarts.
/// * Concurrent requests for the same video share one decode.
/// * At most [maxConcurrent] videos are decoded at a time, so scrolling a
///   long grid never floods the hardware decoders.
class NativeThumbnailService implements ThumbnailService {
  NativeThumbnailService({
    required this._cacheDirectory,
    FrameGrabber? grabber,
    this.maxConcurrent = 2,
    this.size = 360,
  }) : _grabber = grabber ?? _nativeGrabber;

  final Future<Directory> Function() _cacheDirectory;
  final FrameGrabber _grabber;
  final int maxConcurrent;
  final int size;

  final Map<String, Future<File?>> _inFlight = {};
  final Queue<Completer<void>> _waiting = Queue();
  int _running = 0;

  static Future<bool> _nativeGrabber(String videoPath, String imagePath, int size) =>
      FcNativeVideoThumbnail().saveThumbnailToFile(
        srcFile: videoPath,
        destFile: imagePath,
        width: size,
        height: size,
        format: 'jpeg',
        quality: 80,
      );

  @override
  Future<File?> thumbnailFor(File video, {required int sizeBytes, required DateTime modified}) {
    final key = cacheKey(video.path, sizeBytes, modified);
    return _inFlight.putIfAbsent(key, () => _load(video, key));
  }

  /// Stable, file-name-safe key (64-bit FNV-1a).
  @visibleForTesting
  static String cacheKey(String path, int sizeBytes, DateTime modified) {
    var hash = 0xcbf29ce484222325;
    for (final unit in '$path|$sizeBytes|${modified.millisecondsSinceEpoch}'.codeUnits) {
      hash ^= unit;
      hash *= 0x100000001b3; // wraps at 64 bits
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  Future<File?> _load(File video, String key) async {
    final dir = Directory(p.join((await _cacheDirectory()).path, 'thumbnails'));
    final target = File(p.join(dir.path, '$key.jpg'));
    if (await target.exists() && await target.length() > 0) return target;

    await _acquire();
    try {
      await dir.create(recursive: true);
      final ok = await _grabber(video.path, target.path, size);
      if (ok && await target.exists() && await target.length() > 0) return target;
    } catch (e) {
      debugPrint('Thumbnail failed for ${video.path}: $e');
    } finally {
      _release();
    }
    // Allow a retry later (e.g. the file was still being written).
    _inFlight.remove(key);
    return null;
  }

  Future<void> _acquire() async {
    if (_running < maxConcurrent) {
      _running++;
      return;
    }
    final slot = Completer<void>();
    _waiting.add(slot);
    await slot.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _running--;
    }
  }
}
