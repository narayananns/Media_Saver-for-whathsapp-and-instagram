import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/app_exception.dart';

typedef DownloadProgress = void Function(int receivedBytes, int? totalBytes);

/// Streams a remote video into a temporary file, reporting progress.
class VideoDownloader {
  VideoDownloader({
    required this._tempDirectory,
    http.Client? client,
    this._idleTimeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final Future<Directory> Function() _tempDirectory;
  final http.Client _client;
  final Duration _idleTimeout;

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36';

  /// Downloads [url] into `<temp>/<fileName>.part` and returns that file.
  /// The caller is responsible for moving it somewhere permanent.
  Future<File> download(
    Uri url, {
    required String fileName,
    Map<String, String> headers = const {},
    DownloadProgress? onProgress,
  }) async {
    final request = http.Request('GET', url)
      ..headers.addAll({'User-Agent': _userAgent, ...headers});

    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(_idleTimeout);
    } on TimeoutException {
      throw const NetworkException('The download timed out. Please try again.');
    } on SocketException {
      throw const NetworkException('No internet connection.');
    } on http.ClientException {
      throw const NetworkException('No internet connection.');
    }

    if (response.statusCode != 200) {
      await response.stream.drain<void>().catchError((_) {});
      throw NetworkException(
        'Download failed (HTTP ${response.statusCode}). The link may have expired, please try again.',
      );
    }

    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.startsWith('text/') || contentType.contains('json')) {
      await response.stream.drain<void>().catchError((_) {});
      throw const MediaNotFoundException('The link did not return a video file.');
    }

    final dir = await _tempDirectory();
    final file = File(p.join(dir.path, '$fileName.part'));
    final total = response.contentLength;
    var received = 0;

    IOSink? sink;
    try {
      await dir.create(recursive: true);
      sink = file.openWrite();
      await for (final chunk in response.stream.timeout(_idleTimeout)) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
    } on FileSystemException catch (e) {
      await _discard(sink, file);
      throw StorageException('Could not write the video: ${e.message}');
    } catch (_) {
      await _discard(sink, file);
      throw const NetworkException('Connection lost while downloading. Please try again.');
    }

    if (received == 0) {
      await _discard(null, file);
      throw const MediaNotFoundException('The downloaded file was empty.');
    }
    return file;
  }

  Future<void> _discard(IOSink? sink, File file) async {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
