import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../models/media.dart';
import '../widgets/brand_logo.dart';

/// Full-screen playback of a saved or cached video file.
class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.file, required this.title, this.source});

  final File file;
  final String title;
  final MediaSource? source;

  static Route<void> route(File file, String title, {MediaSource? source}) =>
      MaterialPageRoute(
        builder: (_) => VideoPlayerPage(file: file, title: title, source: source),
      );

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final VideoPlayerController _controller =
      VideoPlayerController.file(widget.file);
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _controller
        ..setLooping(true)
        ..play();
    }).catchError((Object _) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() => _controller.value.isPlaying
      ? _controller.pause()
      : _controller.play();

  @override
  Widget build(BuildContext context) {
    final padding = Responsive.of(context).horizontalPadding;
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
        child: _failed
            ? const Center(
                child: Text('This video cannot be played.',
                    style: TextStyle(color: Colors.white70)),
              )
            : !_controller.value.isInitialized
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: _controller.value.aspectRatio,
                            child: GestureDetector(
                              onTap: _togglePlay,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  VideoPlayer(_controller),
                                  _PlayOverlay(controller: _controller),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: padding, vertical: 8),
                        child: _Controls(controller: _controller, onToggle: _togglePlay),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _PlayOverlay extends StatelessWidget {
  const _PlayOverlay({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) => AnimatedOpacity(
        opacity: value.isPlaying ? 0 : 1,
        duration: const Duration(milliseconds: 200),
        child: const CircleAvatar(
          radius: 34,
          backgroundColor: Colors.black45,
          child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 44),
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.controller, required this.onToggle});

  final VideoPlayerController controller;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Colors.white70,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) => Row(
        children: [
          IconButton(
            onPressed: onToggle,
            color: Colors.white,
            tooltip: value.isPlaying ? 'Pause' : 'Play',
            icon: Icon(value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
          Text(formatDuration(value.position), style: style),
          Expanded(
            child: VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            ),
          ),
          Text(formatDuration(value.duration), style: style),
        ],
      ),
    );
  }
}
