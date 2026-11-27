// Manual smoke test against the real instagram.com (not part of the suite).
//
//   dart run tool/live_check.dart <instagram-link> [--download]
//
// Resolves the link with the app's InstagramExtractor and, with --download,
// fetches the whole video with the app's VideoDownloader and checks that the
// result is a valid MP4.
import 'dart:io';

import 'package:media_saver/core/instagram_url.dart';
import 'package:media_saver/services/instagram/instagram_extractor.dart';
import 'package:media_saver/services/video_downloader.dart';

Future<void> main(List<String> args) async {
  final links = args.where((a) => !a.startsWith('--')).toList();
  if (links.isEmpty) {
    stderr.writeln('usage: dart run tool/live_check.dart <link> [--download]');
    exit(64);
  }
  final link = InstagramUrl.tryParse(links.first);
  if (link == null) {
    stdout.writeln('INVALID: ${InstagramUrl.validate(links.first)}');
    exit(1);
  }

  final ResolvedInstagramVideo video;
  try {
    video = await InstagramExtractor().resolve(link);
    stdout.writeln('OK @${video.username} ${link.shortcode}');
  } catch (e) {
    stdout.writeln('FAILED ${link.shortcode}: $e');
    exit(1);
  }

  if (!args.contains('--download')) return;
  final temp = await Directory.systemTemp.createTemp('live_check');
  try {
    final file = await VideoDownloader(tempDirectory: () async => temp).download(
      video.videoUrl,
      fileName: 'ig_${video.shortcode}.mp4',
      headers: const {'Referer': 'https://www.instagram.com/'},
    );
    final header = (await file.openRead(4, 8).first);
    final isMp4 = String.fromCharCodes(header) == 'ftyp';
    stdout.writeln('DOWNLOADED ${(await file.length()) ~/ 1024} KB, mp4=$isMp4');
    if (!isMp4) exit(1);
  } finally {
    await temp.delete(recursive: true);
  }
}
