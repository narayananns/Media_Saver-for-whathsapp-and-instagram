import 'package:flutter/foundation.dart';

import '../core/app_exception.dart';
import '../core/instagram_url.dart';
import '../models/media.dart';
import '../services/instagram/instagram_extractor.dart';
import '../services/media_library.dart';
import '../services/video_downloader.dart';

enum DownloadPhase { idle, resolving, downloading, saving, completed, failed }

/// Drives the Instagram flow: validate link → find video → download →
/// store in the Instagram collection and the device gallery.
class InstagramDownloadController extends ChangeNotifier {
  InstagramDownloadController({
    required this._extractor,
    required this._downloader,
    required this._library,
  });

  final InstagramExtractor _extractor;
  final VideoDownloader _downloader;
  final MediaLibrary _library;

  DownloadPhase _phase = DownloadPhase.idle;
  double? _progress;
  String? _error;
  SavedMedia? _latest;
  bool _wasAlreadySaved = false;
  String? _galleryWarning;
  bool _disposed = false;
  bool _listening = false;

  DownloadPhase get phase => _phase;

  /// 0..1 while downloading, `null` when the size is unknown.
  double? get progress => _progress;

  /// User-facing reason of the last failure.
  String? get error => _error;

  /// The video from the last successful request, shown right below the
  /// form. Cleared when it is removed from the collection or dismissed.
  SavedMedia? get latest => _latest;

  /// True when [latest] was already in the collection (nothing downloaded).
  bool get wasAlreadySaved => _wasAlreadySaved;

  /// Set when the video is in the app but could not be copied to the
  /// device gallery.
  String? get galleryWarning => _galleryWarning;

  bool get isBusy =>
      _phase == DownloadPhase.resolving ||
      _phase == DownloadPhase.downloading ||
      _phase == DownloadPhase.saving;

  /// `ig_<shortcode>@<username>.mp4`, or `ig_<shortcode>.mp4` when the
  /// account is unknown.
  static String fileNameFor(String shortcode, [String? username]) =>
      username == null ? 'ig_$shortcode.mp4' : 'ig_$shortcode@$username.mp4';

  static bool isFileFor(String fileName, String shortcode) =>
      fileName == 'ig_$shortcode.mp4' || fileName.startsWith('ig_$shortcode@');

  Future<SavedMedia?> _existing(String shortcode) =>
      _library.findWhere(MediaSource.instagram, (name) => isFileFor(name, shortcode));

  Future<void> download(String input) async {
    if (isBusy) return;
    _listenToLibrary();

    final link = InstagramUrl.tryParse(input);
    if (link == null) {
      _fail(InstagramUrl.validate(input) ?? 'Invalid link');
      return;
    }

    _latest = null;
    _wasAlreadySaved = false;
    _galleryWarning = null;
    _update(DownloadPhase.resolving);
    try {
      if (!link.isShareLink) {
        final existing = await _existing(link.shortcode);
        if (existing != null) return _complete(existing, alreadySaved: true);
      }

      final resolved = await _extractor.resolve(link);
      final existing = await _existing(resolved.shortcode);
      if (existing != null) return _complete(existing, alreadySaved: true);

      final fileName = fileNameFor(resolved.shortcode, resolved.username);
      _update(DownloadPhase.downloading, progress: 0);
      final temp = await _downloader.download(
        resolved.videoUrl,
        fileName: fileName,
        headers: const {'Referer': 'https://www.instagram.com/'},
        onProgress: _onProgress,
      );

      _update(DownloadPhase.saving);
      final result = await _library.save(
        temp,
        MediaSource.instagram,
        fileName: fileName,
        move: true,
      );
      _galleryWarning = result.galleryError;
      _complete(result.media, alreadySaved: false);
    } on AppException catch (e) {
      _fail(e.message);
    } catch (e) {
      debugPrint('Instagram download failed: $e');
      _fail('Something went wrong. Please try again.');
    }
  }

  /// Clears a failure message, e.g. when the user edits the link. A shown
  /// video stays until the next download starts or it is dismissed.
  void clearError() {
    if (_phase != DownloadPhase.failed) return;
    _update(DownloadPhase.idle);
  }

  /// Hides the inline video (it stays in the collection).
  void dismissLatest() {
    if (isBusy) return;
    _latest = null;
    _wasAlreadySaved = false;
    _galleryWarning = null;
    _update(DownloadPhase.idle);
  }

  void _complete(SavedMedia media, {required bool alreadySaved}) {
    _latest = media;
    _wasAlreadySaved = alreadySaved;
    _update(DownloadPhase.completed);
  }

  void _fail(String message) {
    _error = message;
    _phase = DownloadPhase.failed;
    _progress = null;
    _notify();
  }

  void _onProgress(int received, int? total) {
    final next = (total == null || total <= 0) ? null : received / total;
    final changed = next == null
        ? _progress != null
        : _progress == null || (next - _progress!) >= 0.01 || next >= 1;
    if (!changed) return;
    _progress = next;
    _notify();
  }

  void _update(DownloadPhase phase, {double? progress}) {
    _phase = phase;
    _progress = progress;
    _error = null;
    _notify();
  }

  /// Drops [latest] when the user removes it from the collection.
  void _listenToLibrary() {
    if (_listening) return;
    _listening = true;
    _library.addListener(_onLibraryChanged);
  }

  void _onLibraryChanged() {
    final latest = _latest;
    if (latest == null || isBusy) return;
    final stillThere = _library
        .items(MediaSource.instagram)
        .any((m) => m.file.path == latest.file.path);
    if (!stillThere) dismissLatest();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_listening) _library.removeListener(_onLibraryChanged);
    super.dispose();
  }
}
