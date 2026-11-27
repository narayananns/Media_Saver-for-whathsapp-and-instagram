import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/app_exception.dart';
import 'package:media_saver/models/media.dart';
import 'package:media_saver/services/media_library.dart';
import 'package:path/path.dart' as p;

import '../helpers/fakes.dart';

void main() {
  late Directory root;
  late Directory scratch;
  late FakeGallerySaver gallery;
  late MediaLibrary library;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('library_root');
    scratch = await Directory.systemTemp.createTemp('library_scratch');
    gallery = FakeGallerySaver();
    library = MediaLibrary(rootDirectory: () async => root, gallerySaver: gallery);
  });

  tearDown(() async {
    await root.delete(recursive: true);
    await scratch.delete(recursive: true);
  });

  Future<File> scratchFile(String name, [List<int> bytes = const [1, 2, 3]]) =>
      File(p.join(scratch.path, name)).writeAsBytes(bytes);

  test('starts empty and creates one folder per source', () async {
    await library.refresh(MediaSource.instagram);
    await library.refresh(MediaSource.whatsapp);

    expect(library.items(MediaSource.instagram), isEmpty);
    expect(library.isLoaded(MediaSource.instagram), isTrue);
    expect(Directory(p.join(root.path, 'instagram')).existsSync(), isTrue);
    expect(Directory(p.join(root.path, 'whatsapp')).existsSync(), isTrue);
  });

  test('save(move: true) moves a download into the Instagram collection and gallery',
      () async {
    final temp = await scratchFile('ig_ABC.mp4.part');
    var notified = 0;
    library.addListener(() => notified++);

    final result = await library.save(temp, MediaSource.instagram,
        fileName: 'ig_ABC.mp4', move: true);

    final expectedPath = p.join(root.path, 'instagram', 'ig_ABC.mp4');
    expect(result.savedToGallery, isTrue);
    expect(result.media.file.path, expectedPath);
    expect(result.media.sizeBytes, 3);
    expect(await File(expectedPath).readAsBytes(), [1, 2, 3]);
    expect(temp.existsSync(), isFalse, reason: 'temporary file is consumed');
    expect(gallery.saved.single.album, 'Media Saver Instagram');
    expect(gallery.saved.single.path, expectedPath);
    expect(library.items(MediaSource.instagram).single.name, 'ig_ABC.mp4');
    expect(library.containsName(MediaSource.instagram, 'ig_ABC.mp4'), isTrue);
    expect(await library.exists(MediaSource.instagram, 'ig_ABC.mp4'), isTrue);
    expect(notified, greaterThan(0));
  });

  test('save without move copies (WhatsApp statuses stay in WhatsApp)', () async {
    final status = await scratchFile('status1.mp4');

    await library.save(status, MediaSource.whatsapp, fileName: 'wa_status1.mp4');

    expect(status.existsSync(), isTrue);
    expect(library.items(MediaSource.whatsapp).single.name, 'wa_status1.mp4');
    expect(gallery.saved.single.album, 'Media Saver WhatsApp');
  });

  test('collections are kept separate', () async {
    await library.save(await scratchFile('a.mp4'), MediaSource.instagram, fileName: 'ig_a.mp4');
    await library.save(await scratchFile('b.mp4'), MediaSource.whatsapp, fileName: 'wa_b.mp4');

    expect(library.items(MediaSource.instagram).map((m) => m.name), ['ig_a.mp4']);
    expect(library.items(MediaSource.whatsapp).map((m) => m.name), ['wa_b.mp4']);
    expect(library.containsName(MediaSource.instagram, 'wa_b.mp4'), isFalse);
  });

  test('a gallery failure keeps the in-app copy and reports the reason', () async {
    gallery.error = const PermissionDeniedException('Gallery access was denied');

    final result = await library.save(await scratchFile('x.mp4'), MediaSource.instagram,
        fileName: 'ig_x.mp4', move: true);

    expect(result.savedToGallery, isFalse);
    expect(result.galleryError, 'Gallery access was denied');
    expect(result.media.file.existsSync(), isTrue);
  });

  test('refresh lists only videos, newest first', () async {
    final dir = await library.directoryFor(MediaSource.instagram);
    final old = await File(p.join(dir.path, 'old.mp4')).writeAsBytes([1]);
    await old.setLastModified(DateTime(2025, 1, 1));
    final recent = await File(p.join(dir.path, 'new.MP4')).writeAsBytes([1, 2]);
    await recent.setLastModified(DateTime(2026, 1, 1));
    await File(p.join(dir.path, 'notes.txt')).writeAsString('ignore me');
    await File(p.join(dir.path, 'partial.mp4.part')).writeAsBytes([1]);
    await Directory(p.join(dir.path, 'nested.mp4')).create();

    await library.refresh(MediaSource.instagram);

    expect(library.items(MediaSource.instagram).map((m) => m.name), ['new.MP4', 'old.mp4']);
  });

  test('delete removes the file from the collection', () async {
    final result = await library.save(await scratchFile('d.mp4'), MediaSource.whatsapp,
        fileName: 'wa_d.mp4');

    await library.delete(result.media);

    expect(result.media.file.existsSync(), isFalse);
    expect(library.items(MediaSource.whatsapp), isEmpty);
  });

  test('saving a missing file throws StorageException', () async {
    expect(
      () => library.save(File(p.join(scratch.path, 'missing.mp4')), MediaSource.whatsapp,
          fileName: 'wa_missing.mp4'),
      throwsA(isA<StorageException>()),
    );
  });
}
