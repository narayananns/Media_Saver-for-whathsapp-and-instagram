import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/media.dart';
import '../../services/app_services.dart';
import '../theme.dart';
import 'brand_logo.dart';

/// Grid card for one video or photo: a real frame (or the photo itself) as
/// preview, with the source gradient as placeholder while it loads.
class VideoTile extends StatelessWidget {
  const VideoTile({
    super.key,
    required this.source,
    this.kind = MediaKind.video,
    required this.file,
    required this.sizeBytes,
    required this.modified,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.action,
    this.badge,
    this.badgeIcon = Icons.check_circle,
  });

  final MediaSource source;
  final MediaKind kind;
  final File file;
  final int sizeBytes;
  final DateTime modified;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Shown in the top-right corner of the preview (save / menu button).
  final Widget? action;

  /// Optional label in the bottom-left corner of the preview.
  final String? badge;
  final IconData badgeIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoThumbnail(
                    source: source,
                    kind: kind,
                    file: file,
                    sizeBytes: sizeBytes,
                    modified: modified,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black26, Colors.transparent, Colors.black38],
                        stops: [0, 0.4, 1],
                      ),
                    ),
                  ),
                  if (kind == MediaKind.video)
                    const Center(
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: Colors.black38,
                        child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: BrandLogo(source, size: 22, style: BrandLogoStyle.badge),
                  ),
                  if (badge != null)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: _Badge(label: badge!, icon: badgeIcon),
                    ),
                  if (action != null) Positioned(top: 4, right: 4, child: action!),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Preview of [file] faded in over the source-colored placeholder: a video
/// frame from the app's [ThumbnailService], or the photo itself.
class VideoThumbnail extends StatefulWidget {
  const VideoThumbnail({
    super.key,
    required this.source,
    this.kind = MediaKind.video,
    required this.file,
    required this.sizeBytes,
    required this.modified,
    this.fit = BoxFit.cover,
  });

  final MediaSource source;
  final MediaKind kind;
  final File file;
  final int sizeBytes;
  final DateTime modified;
  final BoxFit fit;

  @override
  State<VideoThumbnail> createState() => _VideoThumbnailState();
}

class _VideoThumbnailState extends State<VideoThumbnail> {
  Future<File?>? _thumbnail;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _thumbnail ??= _request();
  }

  @override
  void didUpdateWidget(VideoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path ||
        oldWidget.modified != widget.modified ||
        oldWidget.sizeBytes != widget.sizeBytes) {
      _thumbnail = _request();
    }
  }

  Future<File?> _request() => widget.kind == MediaKind.photo
      ? Future.value(widget.file)
      : ServicesScope.of(context)
          .thumbnails
          .thumbnailFor(widget.file, sizeBytes: widget.sizeBytes, modified: widget.modified);

  @override
  Widget build(BuildContext context) {
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppTheme.gradientFor(widget.source),
        ),
      ),
    );
    final cacheWidth = (240 * MediaQuery.devicePixelRatioOf(context)).round();
    return FutureBuilder<File?>(
      future: _thumbnail,
      builder: (context, snapshot) {
        final image = snapshot.data;
        return Stack(
          fit: StackFit.expand,
          children: [
            placeholder,
            if (image != null)
              Image.file(
                image,
                key: Key(widget.kind == MediaKind.photo
                    ? 'photo-thumbnail-image'
                    : 'video-thumbnail-image'),
                fit: widget.fit,
                cacheWidth: cacheWidth,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
                  opacity: frame == null && !sync ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: child,
                ),
              ),
          ],
        );
      },
    );
  }
}
