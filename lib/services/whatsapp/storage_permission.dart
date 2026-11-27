import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

enum StorageAccess { granted, denied, permanentlyDenied, unsupported }

/// Access to the shared storage folder where WhatsApp caches statuses.
abstract interface class StoragePermission {
  Future<StorageAccess> check();
  Future<StorageAccess> request();
  Future<bool> openSettings();
}

class DeviceStoragePermission implements StoragePermission {
  const DeviceStoragePermission();

  /// Android 11+ hides other apps' `Android/media` folders behind
  /// "All files access"; older versions only need READ_EXTERNAL_STORAGE.
  Future<Permission?> _permission() async {
    if (!Platform.isAndroid) return null;
    final info = await DeviceInfoPlugin().androidInfo;
    return info.version.sdkInt >= 30
        ? Permission.manageExternalStorage
        : Permission.storage;
  }

  @override
  Future<StorageAccess> check() async {
    final permission = await _permission();
    if (permission == null) return StorageAccess.unsupported;
    return _map(await permission.status);
  }

  @override
  Future<StorageAccess> request() async {
    final permission = await _permission();
    if (permission == null) return StorageAccess.unsupported;
    return _map(await permission.request());
  }

  @override
  Future<bool> openSettings() => openAppSettings();

  static StorageAccess _map(PermissionStatus status) {
    if (status.isGranted || status.isLimited) return StorageAccess.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return StorageAccess.permanentlyDenied;
    }
    return StorageAccess.denied;
  }
}
