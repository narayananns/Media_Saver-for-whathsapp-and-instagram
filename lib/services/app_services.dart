import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_launcher.dart';
import 'file_sharer.dart';
import 'gallery_saver.dart';
import 'instagram/instagram_extractor.dart';
import 'link_opener.dart';
import 'media_library.dart';
import 'shared_link_service.dart';
import 'thumbnail_service.dart';
import 'video_downloader.dart';
import 'whatsapp/storage_permission.dart';
import 'whatsapp/whatsapp_status_service.dart';

/// Every service the UI needs. Swapped for fakes in tests.
class AppServices {
  AppServices({
    required this.instagramExtractor,
    required this.videoDownloader,
    required this.mediaLibrary,
    required this.whatsAppStatusService,
    required this.storagePermission,
    required this.thumbnails,
    required this.linkOpener,
    required this.sharedLinks,
    required this.fileSharer,
    required this.appLauncher,
  });

  /// Production wiring for a real device.
  factory AppServices.device() {
    final client = http.Client();
    return AppServices(
      instagramExtractor: InstagramExtractor(client: client),
      videoDownloader: VideoDownloader(
        client: client,
        tempDirectory: getTemporaryDirectory,
      ),
      mediaLibrary: MediaLibrary(
        rootDirectory: () async => Directory(
          p.join((await getApplicationDocumentsDirectory()).path, 'collections'),
        ),
        gallerySaver: const GalGallerySaver(),
      ),
      whatsAppStatusService: WhatsAppStatusService(),
      storagePermission: const DeviceStoragePermission(),
      thumbnails: NativeThumbnailService(cacheDirectory: getApplicationCacheDirectory),
      linkOpener: const ExternalLinkOpener(),
      sharedLinks: PlatformSharedLinkService(),
      fileSharer: const SystemFileSharer(),
      appLauncher: const PlatformAppLauncher(),
    );
  }

  final InstagramExtractor instagramExtractor;
  final VideoDownloader videoDownloader;
  final MediaLibrary mediaLibrary;
  final WhatsAppStatusService whatsAppStatusService;
  final StoragePermission storagePermission;
  final ThumbnailService thumbnails;
  final LinkOpener linkOpener;
  final SharedLinkService sharedLinks;
  final FileSharer fileSharer;
  final AppLauncher appLauncher;
}

/// Makes [AppServices] available to the whole widget tree.
class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ServicesScope>();
    assert(scope != null, 'No ServicesScope found in context');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(ServicesScope oldWidget) =>
      services != oldWidget.services;
}
