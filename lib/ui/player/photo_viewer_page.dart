import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/media.dart';
import '../widgets/brand_logo.dart';

/// Full-screen photo with pinch-to-zoom and double-tap to zoom.
class PhotoViewerPage extends StatefulWidget {
  const PhotoViewerPage({super.key, required this.file, required this.title, this.source});

  final File file;
  final String title;
  final MediaSource? source;

  static Route<void> route(File file, String title, {MediaSource? source}) =>
      MaterialPageRoute(
        builder: (_) => PhotoViewerPage(file: file, title: title, source: source),
      );

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  final _transform = TransformationController();
  TapDownDetails? _doubleTapAt;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_transform.value != Matrix4.identity()) {
      _transform.value = Matrix4.identity();
      return;
    }
    final at = _doubleTapAt?.localPosition ?? Offset.zero;
    const scale = 2.5;
    _transform.value = Matrix4.identity()
      ..translateByDouble(-at.dx * (scale - 1), -at.dy * (scale - 1), 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Row(
          children: [
            if (widget.source != null) ...[
              BrandLogo(widget.source!, size: 26, style: BrandLogoStyle.badge),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(widget.title, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          onDoubleTapDown: (details) => _doubleTapAt = details,
          onDoubleTap: _toggleZoom,
          child: InteractiveViewer(
            transformationController: _transform,
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Image.file(
                widget.file,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Text(
                  'This photo cannot be shown.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
