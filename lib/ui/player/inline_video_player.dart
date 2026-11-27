import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/formatters.dart';
import '../../models/media.dart';
import '../widgets/video_tile.dart';
import 'video_player_page.dart';

/// Plays a saved video in place. It shows the poster frame first and only
/// creates the (hardware) video decoder when the user taps play.
///
/// Playback pauses automatically when [active] turns false (e.g. the user
/// switches tabs), when the app goes to the background, and when full screen
/// is opened.
class InlineVideoPlayer extends StatefulWidget {
  const InlineVideoPlayer({
    super.key,
    required this.media,
    this.active,
    this.maxHeight = 460,
  });

  final SavedMedia media;
  final ValueListenable<bool>? active;
  final double maxHeight;

  static const Key playButtonKey = Key('inline-player-play');

  @override
  State<InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<InlineVideoPlayer> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _starting = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.active?.addListener(_onActiveChanged);
  }

  @override
  void didUpdateWidget(InlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      oldWidget.active?.removeListener(_onActiveChanged);
      widget.active?.addListener(_onActiveChanged);
    }
    if (oldWidget.media.file.path != widget.media.file.path) {
      _disposeController();
      _failed = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _controller?.pause();
  }

  void _onActiveChanged() {
    if (widget.active?.value == false) _controller?.pause();
  }

  Future<void> _start() async {
    if (_starting) return;
    final existing = _controller;
    if (existing != null) {
      existing.value.isPlaying ? existing.pause() : existing.play();
      return;
    }
    setState(() => _starting = true);
    final controller = VideoPlayerController.file(widget.media.file);
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      setState(() {
        _controller = controller;
        _starting = false;
      });
      await controller.play();
    } catch (_) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _starting = false;
          _failed = true;
        });
      }
    }
  }

  void _openFullScreen() {
    _controller?.pause();
    Navigator.of(context).push(VideoPlayerPage.route(
      widget.media.file,
      widget.media.displayTitle,
      source: widget.media.source,
    ));
  }

  void _disposeController() {
    _controller?.dispose();
    _controller = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.active?.removeListener(_onActiveChanged);
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return LayoutBuilder(builder: (context, constraints) {
      final minHeight = widget.maxHeight < 200 ? widget.maxHeight : 200.0;
      final height = (constraints.maxWidth * 1.25).clamp(minHeight, widget.maxHeight);
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: ColoredBox(
            color: Colors.black,
            child: controller == null ? _poster() : _video(controller),
          ),
        ),
      );
    });
  }

  Widget _poster() {
    final media = widget.media;
    return Stack(
      fit: StackFit.expand,
      children: [
        VideoThumbnail(
          source: media.source,
          file: media.file,
          sizeBytes: media.sizeBytes,
          modified: media.modified,
          fit: BoxFit.contain,
        ),
        Center(
          child: _failed
              ? const _Message('This video cannot be played here.')
              : _starting
                  ? const CircularProgressIndicator(color: Colors.white)
                  : IconButton.filled(
                      key: InlineVideoPlayer.playButtonKey,
                      tooltip: 'Play',
                      iconSize: 40,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
        ),
        Positioned(
          right: 4,
          bottom: 4,
          child: _FullScreenButton(onPressed: _openFullScreen),
        ),
      ],
    );
  }

  Widget _video(VideoPlayerController controller) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: _start,
          child: Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _Controls(
            controller: controller,
            onToggle: _start,
            onFullScreen: _openFullScreen,
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.onToggle,
    required this.onFullScreen,
  });

  final VideoPlayerController controller;
  final VoidCallback onToggle;
  final VoidCallback onFullScreen;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) => Row(
          children: [
            IconButton(
              color: Colors.white,
              tooltip: value.isPlaying ? 'Pause' : 'Play',
              onPressed: onToggle,
              icon: Icon(value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
            Text(formatDuration(value.position), style: style),
            Expanded(
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              ),
            ),
            Text(formatDuration(value.duration), style: style),
            IconButton(
              color: Colors.white,
              tooltip: value.volume == 0 ? 'Unmute' : 'Mute',
              onPressed: () => controller.setVolume(value.volume == 0 ? 1 : 0),
              icon: Icon(value.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            ),
            _FullScreenButton(onPressed: onFullScreen),
          ],
        ),
      ),
    );
  }
}

class _FullScreenButton extends StatelessWidget {
  const _FullScreenButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        color: Colors.white,
        tooltip: 'Full screen',
        onPressed: onPressed,
        icon: const Icon(Icons.fullscreen_rounded),
      );
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(text,
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
      );
}
