import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/controllers/whatsapp_controller.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/media_library.dart';
import 'package:media_saver/services/whatsapp/storage_permission.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';
import 'package:path/path.dart' as p;

import '../helpers/fakes.dart';

void main() {
  late Directory storage;
  late Directory root;
  late String statusDir;
  late FakeGallerySaver gallery;
  late MediaLibrary library;
  late FakeStoragePermission permission;

  setUp(() async {
    storage = await Directory.systemTemp.createTemp('wa_device');
    root = await Directory.systemTemp.createTemp('wa_root');
    statusDir = p.join(storage.path, 'Android', 'media', 'com.whatsapp', 'WhatsApp',
        'Media', '.Statuses');
    gallery = FakeGallerySaver();
    library = MediaLibrary(rootDirectory: () async => root, gallerySaver: gallery);
    permission = FakeStoragePermission();
  });

  tearDown(() async {
    await storage.delete(recursive: true);
    await root.delete(recursive: true);
  });

  Future<void> addStatus(String name) async {
    final file = File(p.join(statusDir, name));
    await file.create(recursive: true);
    await file.writeAsBytes([1, 2, 3, 4]);
  }

  WhatsAppController build({
    WhatsAppStatusService? service,
    bool watch = true,
    Duration pollInterval = const Duration(seconds: 30),
  }) {
    final controller = WhatsAppController(
      service: service ??
          WhatsAppStatusService(statusDirectories: [statusDir], watchEnabled: watch),
      permission: permission,
      library: library,
      pollInterval: pollInterval,
      watchDebounce: const Duration(milliseconds: 50),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  /// Waits (in real time) until [condition] holds or fails after 5 s.
  Future<void> eventually(bool Function() condition, String what) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for: $what');
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  test('with access granted, lists viewed photo and video statuses', () async {
    await addStatus('one.mp4');
    await addStatus('two.mp4');
    await addStatus('image.jpg');
    final controller = build();

    await controller.initialize();

    expect(controller.state, WhatsAppViewState.ready);
    expect(controller.statuses.map((s) => s.name),
        unorderedEquals(['one.mp4', 'two.mp4', 'image.jpg']));
  });

  test('filters by videos and photos with counts', () async {
    await addStatus('one.mp4');
    await addStatus('two.mp4');
    await addStatus('image.jpg');
    final controller = build();
    await controller.initialize();

    expect(controller.countOf(StatusFilter.all), 3);
    expect(controller.countOf(StatusFilter.videos), 2);
    expect(controller.countOf(StatusFilter.photos), 1);

    controller.setFilter(StatusFilter.photos);
    expect(controller.visibleStatuses.map((s) => s.name), ['image.jpg']);
    controller.setFilter(StatusFilter.videos);
    expect(controller.visibleStatuses.map((s) => s.kind), everyElement(MediaKind.video));
  });

  test('saving a photo status copies it and adds it to the gallery as an image', () async {
    await addStatus('image.jpg');
    final controller = build();
    await controller.initialize();

    await controller.save(controller.statuses.single);

    expect(gallery.saved.single.kind, MediaKind.photo);
    expect(library.items(MediaSource.whatsapp).single.name, 'wa_image.jpg');
    expect(library.items(MediaSource.whatsapp).single.kind, MediaKind.photo);
  });

  group('auto refresh (reported issue: a watched status did not appear)', () {
    test('a status watched in WhatsApp appears by itself (folder watching)', () async {
      await addStatus('old.mp4');
      final controller = build(pollInterval: const Duration(hours: 1));
      await controller.initialize();
      controller.startAutoRefresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      await addStatus('just_watched.mp4'); // WhatsApp saves the viewed status

      await eventually(
          () => controller.statuses.any((s) => s.name == 'just_watched.mp4'), 'new status');
      expect(controller.statuses.first.name, 'just_watched.mp4');
      expect(controller.isNew(controller.statuses.first), isTrue);
      expect(controller.isNew(controller.statuses.last), isFalse);
    });

    test('it also appears where file watching is unavailable (polling)', () async {
      await addStatus('old.mp4');
      final controller = build(watch: false, pollInterval: const Duration(milliseconds: 100));
      await controller.initialize();
      controller.startAutoRefresh();

      await addStatus('just_watched.mp4');

      await eventually(
          () => controller.statuses.any((s) => s.name == 'just_watched.mp4'), 'new status');
    });

    test('a status that expired and is watched again comes back', () async {
      await addStatus('status.mp4');
      final controller = build(watch: false, pollInterval: const Duration(milliseconds: 100));
      await controller.initialize();
      controller.startAutoRefresh();

      // WhatsApp removes the file once the status expires or is cleaned up…
      await File(p.join(statusDir, 'status.mp4')).delete();
      await eventually(() => controller.statuses.isEmpty, 'status removed');

      // …and writes it again, with its old post time, when re-watched.
      await addStatus('status.mp4');
      await File(p.join(statusDir, 'status.mp4'))
          .setLastModified(DateTime.now().subtract(const Duration(hours: 20)));

      await eventually(() => controller.statuses.length == 1, 'status back');
      final status = controller.statuses.single;
      expect(DateTime.now().difference(status.seenAt).inMinutes, lessThan(5),
          reason: 'shown as just received, not 20 h ago');
    });

    test('a video still downloading updates when WhatsApp finishes it', () async {
      final file = File(p.join(statusDir, 'growing.mp4'));
      await file.create(recursive: true);
      await file.writeAsBytes([1]);
      final controller = build(watch: false, pollInterval: const Duration(milliseconds: 100));
      await controller.initialize();
      controller.startAutoRefresh();
      expect(controller.statuses.single.sizeBytes, 1);

      await file.writeAsBytes(List.filled(4096, 1), mode: FileMode.append);

      await eventually(() => controller.statuses.single.sizeBytes == 4097, 'size update');
    });

    test('WhatsApp creating its folder later is picked up', () async {
      final controller = build(watch: false, pollInterval: const Duration(milliseconds: 100));
      await controller.initialize();
      expect(controller.state, WhatsAppViewState.folderMissing);
      controller.startAutoRefresh();

      await addStatus('first.mp4');

      await eventually(() => controller.state == WhatsAppViewState.ready, 'ready');
      expect(controller.statuses.single.name, 'first.mp4');
    });

    test('background refreshes do not rebuild the screen when nothing changed', () async {
      await addStatus('one.mp4');
      final controller = build(watch: false, pollInterval: const Duration(milliseconds: 50));
      await controller.initialize();
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.startAutoRefresh();
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(notifications, 0);
      expect(controller.state, WhatsAppViewState.ready, reason: 'no loading flicker');
    });

    test('stopping auto refresh stops scanning', () async {
      final service = FakeWhatsAppStatusService();
      final controller = build(service: service, pollInterval: const Duration(milliseconds: 50));
      await controller.initialize();
      controller.startAutoRefresh();
      await Future<void>.delayed(const Duration(milliseconds: 180));
      controller.stopAutoRefresh();
      final scans = service.scans;

      await Future<void>.delayed(const Duration(milliseconds: 250));
      service.emitChange();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(scans, greaterThan(1));
      expect(service.scans, scans);
      expect(controller.isAutoRefreshing, isFalse);
    });
  });

  test('saving a status copies it into the WhatsApp collection and gallery', () async {
    await addStatus('one.mp4');
    final controller = build();
    await controller.initialize();
    final status = controller.statuses.single;
    expect(controller.isSaved(status), isFalse);

    final future = controller.save(status);
    expect(controller.isSaving(status), isTrue);
    final result = await future;

    expect(controller.isSaving(status), isFalse);
    expect(controller.isSaved(status), isTrue);
    expect(result.savedToGallery, isTrue);
    expect(File(p.join(root.path, 'whatsapp', 'wa_one.mp4')).existsSync(), isTrue);
    expect(status.file.existsSync(), isTrue, reason: 'WhatsApp original is untouched');
    expect(gallery.saved.single.album, 'Media Saver WhatsApp');
  });

  test('deleting from the collection makes the status savable again', () async {
    await addStatus('one.mp4');
    final controller = build();
    await controller.initialize();
    final result = await controller.save(controller.statuses.single);
    var notified = false;
    controller.addListener(() => notified = true);

    await library.delete(result.media);

    expect(notified, isTrue);
    expect(controller.isSaved(controller.statuses.single), isFalse);
  });

  test('missing WhatsApp folder is reported', () async {
    final controller = build();
    await controller.initialize();
    expect(controller.state, WhatsAppViewState.folderMissing);
  });

  test('denied permission asks the user, then loads after granting', () async {
    await addStatus('one.mp4');
    permission
      ..checkResult = StorageAccess.denied
      ..requestResult = StorageAccess.granted;
    final controller = build();

    await controller.initialize();
    expect(controller.state, WhatsAppViewState.permissionRequired);
    expect(controller.permanentlyDenied, isFalse);

    await controller.requestPermission();
    expect(permission.requests, 1);
    expect(controller.state, WhatsAppViewState.ready);
    expect(controller.statuses, hasLength(1));
  });

  test('permanently denied permission points to settings', () async {
    permission
      ..checkResult = StorageAccess.denied
      ..requestResult = StorageAccess.permanentlyDenied;
    final controller = build();
    await controller.initialize();

    await controller.requestPermission();
    expect(controller.state, WhatsAppViewState.permissionRequired);
    expect(controller.permanentlyDenied, isTrue);

    await controller.openSettings();
    expect(permission.settingsOpened, 1);
  });

  test('unsupported platforms (iOS) are reported', () async {
    permission.checkResult = StorageAccess.unsupported;
    final controller = build();
    await controller.initialize();
    expect(controller.state, WhatsAppViewState.unsupported);
  });

  test('read errors are surfaced and can be retried', () async {
    final service = FakeWhatsAppStatusService(
        error: const StorageException('Could not read WhatsApp statuses'));
    final controller = build(service: service);

    await controller.initialize();
    expect(controller.state, WhatsAppViewState.error);
    expect(controller.error, 'Could not read WhatsApp statuses');

    service
      ..error = null
      ..result = StatusScanResult(folderFound: true, statuses: [fakeStatus('x.mp4')]);
    await controller.load();
    expect(controller.state, WhatsAppViewState.ready);
    expect(controller.error, isNull);
  });

  test('uses separate collection from Instagram', () async {
    await addStatus('one.mp4');
    final controller = build();
    await controller.initialize();
    await controller.save(controller.statuses.single);

    expect(library.items(MediaSource.instagram), isEmpty);
    expect(library.items(MediaSource.whatsapp), hasLength(1));
  });
}
