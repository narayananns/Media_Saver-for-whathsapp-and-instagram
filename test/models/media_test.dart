import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/models/media.dart';

SavedMedia _media(String name, [MediaSource source = MediaSource.instagram]) => SavedMedia(
      file: File('/c/${source.folderName}/$name'),
      source: source,
      sizeBytes: 1,
      modified: DateTime(2026),
    );

void main() {
  test('Instagram files with an account show @username', () {
    expect(_media('ig_DYK5yTbkVyJ@natgeosociety.mp4').displayTitle, '@natgeosociety');
    expect(_media('ig_C9-ab_Cd12@paige.tingey.mp4').instagramUsername, 'paige.tingey');
  });

  test('other files show their file name', () {
    expect(_media('ig_DYK5yTbkVyJ.mp4').displayTitle, 'ig_DYK5yTbkVyJ.mp4');
    expect(_media('ig_DYK5yTbkVyJ.mp4').instagramUsername, isNull);
    expect(_media('wa_abc.mp4', MediaSource.whatsapp).displayTitle, 'wa_abc.mp4');
  });

  test('each source has its own gallery album', () {
    expect(MediaSource.instagram.galleryAlbum, 'Media Saver Instagram');
    expect(MediaSource.whatsapp.galleryAlbum, 'Media Saver WhatsApp');
  });

  test('video extensions', () {
    expect(isVideoPath('/a/b.MP4'), isTrue);
    expect(isVideoPath('/a/b.3gp'), isTrue);
    expect(isVideoPath('/a/b.jpg'), isFalse);
    expect(isVideoPath('/a/.nomedia'), isFalse);
  });

  test('saved WhatsApp statuses are prefixed', () {
    final status = WhatsAppStatus(
      file: File('/s/AbC123.mp4'),
      sizeBytes: 1,
      modified: DateTime(2026),
    );
    expect(status.savedFileName, 'wa_AbC123.mp4');
  });
}
