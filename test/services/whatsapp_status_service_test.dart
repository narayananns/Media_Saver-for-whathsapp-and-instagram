import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/whatsapp/whatsapp_status_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory storage;

  setUp(() async => storage = await Directory.systemTemp.createTemp('wa_storage'));
  tearDown(() async => storage.delete(recursive: true));

  String dir(String name) => p.join(storage.path, name, 'Media', '.Statuses');

  Future<File> write(String folder, String name, List<int> bytes, [DateTime? modified]) async {
    final file = File(p.join(folder, name));
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
    if (modified != null) await file.setLastModified(modified);
    return file;
  }

  test('default folders cover WhatsApp and WhatsApp Business on old and new Android', () {
    final dirs = WhatsAppStatusService.defaultStatusDirectories;
    expect(dirs, contains(contains('Android/media/com.whatsapp/WhatsApp/Media/.Statuses')));
    expect(dirs, contains(contains('com.whatsapp.w4b')));
    expect(dirs, contains('/storage/emulated/0/WhatsApp/Media/.Statuses'));
  });

  test('reports a missing WhatsApp folder', () async {
    final service = WhatsAppStatusService(statusDirectories: [dir('WhatsApp')]);
    final result = await service.scanStatuses();
    expect(result.folderFound, isFalse);
    expect(result.statuses, isEmpty);
  });

  test('lists photo and video statuses from every folder, skipping other files', () async {
    final whatsapp = dir('WhatsApp');
    final business = dir('WhatsApp Business');
    await write(whatsapp, 'a.mp4', [1, 2, 3], DateTime(2026, 9, 27));
    await write(whatsapp, 'photo.jpg', [1], DateTime(2026, 9, 26));
    await write(whatsapp, '.nomedia', [], DateTime(2026, 9, 28));
    await write(whatsapp, 'empty.mp4', [], DateTime(2026, 9, 28));
    await write(whatsapp, 'download.tmp', [1], DateTime(2026, 9, 28));
    await write(business, 'b.mp4', [1], DateTime(2026, 9, 28));

    final result = await WhatsAppStatusService(
      statusDirectories: [whatsapp, business, dir('Missing')],
    ).scanStatuses();

    expect(result.folderFound, isTrue);
    expect(result.statuses.map((s) => s.name), unorderedEquals(['a.mp4', 'photo.jpg', 'b.mp4']));
    final photo = result.statuses.singleWhere((s) => s.name == 'photo.jpg');
    expect(photo.kind, MediaKind.photo);
    expect(result.statuses.singleWhere((s) => s.name == 'a.mp4').kind, MediaKind.video);
    expect(photo.savedFileName, 'wa_photo.jpg');
  });

  test('a status downloaded again with its old post time is listed first', () async {
    // Reported issue: a re-watched status keeps WhatsApp's original
    // timestamp, so sorting by modification time buried it in the list.
    final whatsapp = dir('WhatsApp');
    await write(whatsapp, 'recent.mp4', [1], DateTime.now().subtract(const Duration(hours: 1)));
    // File times have 1 s resolution on some file systems.
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await write(whatsapp, 'rewatched.mp4', [1, 2],
        DateTime.now().subtract(const Duration(hours: 20)));

    final result = await WhatsAppStatusService(statusDirectories: [whatsapp]).scanStatuses();

    expect(result.statuses.first.name, 'rewatched.mp4');
    final rewatched = result.statuses.first;
    expect(rewatched.seenAt.isAfter(rewatched.modified), isTrue);
    expect(DateTime.now().difference(rewatched.seenAt).inMinutes, lessThan(5));
  });

  test('a video that is still downloading is picked up again as it grows', () async {
    final whatsapp = dir('WhatsApp');
    final service = WhatsAppStatusService(statusDirectories: [whatsapp]);
    final file = await write(whatsapp, 'big.mp4', List.filled(10, 1));

    expect((await service.scanStatuses()).statuses.single.sizeBytes, 10);
    await file.writeAsBytes(List.filled(5000, 1), mode: FileMode.append);
    expect((await service.scanStatuses()).statuses.single.sizeBytes, 5010);
  });

  test('an existing but empty folder is found with no statuses', () async {
    final whatsapp = dir('WhatsApp');
    await Directory(whatsapp).create(recursive: true);
    final result = await WhatsAppStatusService(statusDirectories: [whatsapp]).scanStatuses();
    expect(result.folderFound, isTrue);
    expect(result.statuses, isEmpty);
  });

  test('changes() reports new status files as WhatsApp writes them', () async {
    final whatsapp = dir('WhatsApp');
    await Directory(whatsapp).create(recursive: true);
    final service = WhatsAppStatusService(statusDirectories: [whatsapp]);

    final events = <void>[];
    final subscription = service.changes().listen(events.add);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await write(whatsapp, 'new.mp4', [1, 2, 3]);

    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (events.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await subscription.cancel();
    expect(events, isNotEmpty);
  });

  test('changes() is silent when watching is disabled or no folder exists', () async {
    expect(await WhatsAppStatusService(statusDirectories: [dir('WhatsApp')], watchEnabled: false)
        .changes()
        .isEmpty, isTrue);

    final events = <void>[];
    final sub = WhatsAppStatusService(statusDirectories: [dir('Missing')]).changes().listen(events.add);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await sub.cancel();
    expect(events, isEmpty);
  });
}
