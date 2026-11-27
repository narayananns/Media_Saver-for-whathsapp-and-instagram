import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/app_exception.dart';
import '../../models/media.dart';

class StatusScanResult {
  const StatusScanResult({required this.folderFound, required this.statuses});

  /// Whether any WhatsApp status folder exists on the device.
  final bool folderFound;

  /// Photo and video statuses, most recently received first.
  final List<WhatsAppStatus> statuses;
}

/// Lists the statuses WhatsApp keeps on the device after the user views
/// them, and reports when that folder changes. Works entirely offline by
/// reading the local status folders.
class WhatsAppStatusService {
  WhatsAppStatusService({List<String>? statusDirectories, this.watchEnabled = true})
      : statusDirectories = statusDirectories ?? defaultStatusDirectories;

  final List<String> statusDirectories;

  /// Set to false to rely on polling only (used in tests).
  final bool watchEnabled;

  static const String _storage = '/storage/emulated/0';

  /// WhatsApp and WhatsApp Business, for Android 11+ and older layouts.
  static const List<String> defaultStatusDirectories = [
    '$_storage/Android/media/com.whatsapp/WhatsApp/Media/.Statuses',
    '$_storage/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses',
    '$_storage/WhatsApp/Media/.Statuses',
    '$_storage/WhatsApp Business/Media/.Statuses',
  ];

  Future<StatusScanResult> scanStatuses() async {
    var folderFound = false;
    final statuses = <WhatsAppStatus>[];
    FileSystemException? lastError;

    for (final path in statusDirectories) {
      final dir = Directory(path);
      try {
        if (!await dir.exists()) continue;
        folderFound = true;
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! File || mediaKindOf(entity.path) == null) continue;
          final FileStat stat;
          try {
            stat = await entity.stat();
          } on FileSystemException {
            continue; // Removed by WhatsApp while listing.
          }
          if (stat.type != FileSystemEntityType.file || stat.size == 0) continue;
          statuses.add(WhatsAppStatus(
            file: entity,
            sizeBytes: stat.size,
            modified: stat.modified,
            seenAt: stat.changed.isAfter(stat.modified) ? stat.changed : stat.modified,
          ));
        }
      } on FileSystemException catch (e) {
        // One unreadable folder (e.g. WhatsApp Business not accessible)
        // must not hide the statuses of the others.
        debugPrint('Cannot read $path: ${e.message}');
        lastError = e;
      }
    }

    if (!folderFound && lastError != null) {
      throw StorageException('Could not read WhatsApp statuses: ${lastError.message}');
    }
    // Newest first; ties (same second) broken by name so the order is stable
    // between scans and tiles don't jump around.
    statuses.sort((a, b) {
      final byTime = b.seenAt.compareTo(a.seenAt);
      return byTime != 0 ? byTime : a.name.compareTo(b.name);
    });
    return StatusScanResult(folderFound: folderFound, statuses: statuses);
  }

  /// Emits whenever a file in one of the existing status folders is added,
  /// changed, moved or deleted. Emits nothing where file watching is not
  /// supported; callers also poll as a fallback.
  Stream<void> changes() {
    if (!watchEnabled) return const Stream.empty();
    final controller = StreamController<void>();
    final subscriptions = <StreamSubscription<FileSystemEvent>>[];
    controller.onListen = () {
      for (final path in statusDirectories) {
        final dir = Directory(path);
        try {
          if (!dir.existsSync()) continue;
          subscriptions.add(dir.watch().listen(
                (_) => controller.add(null),
                onError: (Object e) => debugPrint('Watching $path failed: $e'),
              ));
        } catch (e) {
          debugPrint('Cannot watch $path: $e');
        }
      }
    };
    controller.onCancel = () async {
      for (final s in subscriptions) {
        await s.cancel();
      }
    };
    return controller.stream;
  }
}
