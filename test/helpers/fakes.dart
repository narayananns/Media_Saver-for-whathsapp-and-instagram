import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/core/instagram_url.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/app_services.dart';
import 'package:media_saver/services/gallery_saver.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/services/app_launcher.dart';
import 'package:media_saver/services/file_sharer.dart';
import 'package:media_saver/services/link_opener.dart';
import 'package:media_saver/services/shared_link_service.dart';
import 'package:media_saver/services/media_library.dart';
import 'package:media_saver/services/thumbnail_service.dart';
import 'package:media_saver/services/video_downloader.dart';
import 'package:media_saver/services/whatsapp/storage_permission.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';

class FakeGallerySaver implements GallerySaver {
  FakeGallerySaver({this.error});

  AppException? error;
  final List<({String path, String album, MediaKind kind})> saved = [];

  @override
  Future<void> save(String path, {required MediaKind kind, required String album}) async {
    if (error != null) throw error!;
    saved.add((path: path, album: album, kind: kind));
  }
}

class FakeStoragePermission implements StoragePermission {
  FakeStoragePermission({
    this.checkResult = StorageAccess.granted,
    this.requestResult = StorageAccess.granted,
  });

  StorageAccess checkResult;
  StorageAccess requestResult;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<StorageAccess> check() async => checkResult;

  @override
  Future<StorageAccess> request() async {
    requests++;
    checkResult = requestResult;
    return requestResult;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}

class FakeInstagramExtractor implements InstagramExtractor {
  FakeInstagramExtractor(this.handler);

  Future<ResolvedInstagramVideo> Function(InstagramUrl link) handler;
  final List<InstagramUrl> calls = [];

  @override
  Future<ResolvedInstagramVideo> resolve(InstagramUrl link) {
    calls.add(link);
    return handler(link);
  }
}

class FakeVideoDownloader implements VideoDownloader {
  FakeVideoDownloader({this.error});

  AppException? error;
  final List<Uri> calls = [];

  @override
  Future<File> download(
    Uri url, {
    required String fileName,
    Map<String, String> headers = const {},
    DownloadProgress? onProgress,
  }) async {
    calls.add(url);
    if (error != null) throw error!;
    onProgress?.call(50, 100);
    onProgress?.call(100, 100);
    return File('/tmp/$fileName.part');
  }
}

class FakeWhatsAppStatusService implements WhatsAppStatusService {
  FakeWhatsAppStatusService({this.result, this.error});

  StatusScanResult? result;
  AppException? error;
  int scans = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Simulates WhatsApp writing to the status folder.
  void emitChange() => _changes.add(null);

  @override
  List<String> get statusDirectories => const [];

  @override
  bool get watchEnabled => true;

  @override
  Future<StatusScanResult> scanStatuses() async {
    scans++;
    if (error != null) throw error!;
    return result ?? const StatusScanResult(folderFound: true, statuses: []);
  }

  @override
  Stream<void> changes() => _changes.stream;
}

/// In-memory [MediaLibrary] for widget tests (no file system access).
class FakeMediaLibrary extends ChangeNotifier implements MediaLibrary {
  FakeMediaLibrary({this.galleryError});

  String? galleryError;
  final Map<MediaSource, List<SavedMedia>> _items = {
    for (final s in MediaSource.values) s: <SavedMedia>[],
  };

  void seed(MediaSource source, String name) {
    _items[source]!.insert(0, _media(source, name));
  }

  SavedMedia _media(MediaSource source, String name) => SavedMedia(
        file: File('/fake/${source.folderName}/$name'),
        source: source,
        sizeBytes: 2 * 1024 * 1024,
        modified: DateTime(2026, 9, 28, 10, 30),
      );

  @override
  List<SavedMedia> items(MediaSource source) => List.unmodifiable(_items[source]!);

  @override
  bool isLoaded(MediaSource source) => true;

  @override
  bool containsName(MediaSource source, String fileName) =>
      _items[source]!.any((m) => m.name == fileName);

  @override
  Future<Directory> directoryFor(MediaSource source) async =>
      Directory('/fake/${source.folderName}');

  @override
  Future<void> refresh(MediaSource source) async => notifyListeners();

  @override
  Future<bool> exists(MediaSource source, String fileName) async =>
      containsName(source, fileName);

  @override
  Future<SavedMedia?> findWhere(MediaSource source, bool Function(String name) test) async {
    for (final m in _items[source]!) {
      if (test(m.name)) return m;
    }
    return null;
  }

  @override
  Future<SaveResult> save(
    File input,
    MediaSource source, {
    required String fileName,
    bool move = false,
  }) async {
    final media = _media(source, fileName);
    _items[source]!.insert(0, media);
    notifyListeners();
    return SaveResult(media: media, galleryError: galleryError);
  }

  @override
  Future<void> delete(SavedMedia media) async {
    _items[media.source]!.removeWhere((m) => m.name == media.name);
    notifyListeners();
  }
}

/// Returns a (non-existent) JPEG path for every video, or `null` when
/// [available] is false.
class FakeThumbnailService implements ThumbnailService {
  bool available = true;
  final List<String> requested = [];

  @override
  Future<File?> thumbnailFor(File video,
      {required int sizeBytes, required DateTime modified}) async {
    requested.add(video.path);
    return available ? File('${video.path}.jpg') : null;
  }
}

class FakeSharedLinkService implements SharedLinkService {
  FakeSharedLinkService({this.launchLink});

  /// Link the app is "launched" with from a share sheet.
  String? launchLink;
  final StreamController<String> _links = StreamController<String>.broadcast();

  /// Simulates Instagram → Share → Media Saver while the app is open.
  void share(String link) => _links.add(link);

  @override
  Future<String?> initialLink() async {
    final link = launchLink;
    launchLink = null;
    return link;
  }

  @override
  Stream<String> get links => _links.stream;
}

class FakeFileSharer implements FileSharer {
  bool succeed = true;
  final List<String> shared = [];

  @override
  Future<bool> shareFile(String path, {String? text}) async {
    shared.add(path);
    return succeed;
  }
}

class FakeAppLauncher implements AppLauncher {
  bool installed = true;
  int opened = 0;

  @override
  Future<bool> openWhatsApp() async {
    opened++;
    return installed;
  }
}

class FakeLinkOpener implements LinkOpener {
  bool succeed = true;
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return succeed;
  }
}

WhatsAppStatus fakeStatus(String name, {int minutesAgo = 0, int sizeBytes = 1024 * 1024}) =>
    WhatsAppStatus(
      file: File('/fake/statuses/$name'),
      sizeBytes: sizeBytes,
      modified: DateTime(2026, 9, 28, 12).subtract(Duration(minutes: minutesAgo)),
    );

class TestServices {
  TestServices({
    FakeInstagramExtractor? extractor,
    FakeVideoDownloader? downloader,
    FakeMediaLibrary? library,
    FakeWhatsAppStatusService? whatsApp,
    FakeStoragePermission? permission,
    FakeThumbnailService? thumbnails,
    FakeLinkOpener? linkOpener,
    FakeSharedLinkService? sharedLinks,
  })  : thumbnails = thumbnails ?? FakeThumbnailService(),
        linkOpener = linkOpener ?? FakeLinkOpener(),
        sharedLinks = sharedLinks ?? FakeSharedLinkService(),
        extractor = extractor ??
            FakeInstagramExtractor((link) async => ResolvedInstagramVideo(
                  shortcode: link.shortcode,
                  videoUrl: Uri.parse('https://cdn.example.com/${link.shortcode}.mp4'),
                )),
        downloader = downloader ?? FakeVideoDownloader(),
        library = library ?? FakeMediaLibrary(),
        whatsApp = whatsApp ?? FakeWhatsAppStatusService(),
        permission = permission ?? FakeStoragePermission();

  final FakeInstagramExtractor extractor;
  final FakeVideoDownloader downloader;
  final FakeMediaLibrary library;
  final FakeWhatsAppStatusService whatsApp;
  final FakeStoragePermission permission;
  final FakeThumbnailService thumbnails;
  final FakeLinkOpener linkOpener;
  final FakeSharedLinkService sharedLinks;
  final FakeFileSharer fileSharer = FakeFileSharer();
  final FakeAppLauncher appLauncher = FakeAppLauncher();

  AppServices build() => AppServices(
        instagramExtractor: extractor,
        videoDownloader: downloader,
        mediaLibrary: library,
        whatsAppStatusService: whatsApp,
        storagePermission: permission,
        thumbnails: thumbnails,
        linkOpener: linkOpener,
        sharedLinks: sharedLinks,
        fileSharer: fileSharer,
        appLauncher: appLauncher,
      );
}
