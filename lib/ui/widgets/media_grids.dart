import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_exception.dart';
import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../models/media.dart';
import '../../services/app_services.dart';
import '../player/photo_viewer_page.dart';
import '../player/video_player_page.dart';
import 'brand_logo.dart';
import 'video_tile.dart';

SliverGridDelegate videoGridDelegate(BuildContext context) =>
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: Responsive.of(context).gridColumns,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 0.78,
    );

/// Opens the original Instagram post of [media] in the Instagram app (or
/// the browser when Instagram is not installed).
Future<void> openInInstagram(BuildContext context, SavedMedia media) async {
  final uri = media.instagramPostUri;
  if (uri == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final opened = await ServicesScope.of(context).linkOpener.open(uri);
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open Instagram on this device.')),
    );
  }
}

/// Opens [file] full screen: the video player or the photo viewer.
void openMedia(
  BuildContext context, {
  required File file,
  required MediaKind kind,
  required String title,
  required MediaSource source,
}) =>
    Navigator.of(context).push(switch (kind) {
      MediaKind.video => VideoPlayerPage.route(file, title, source: source),
      MediaKind.photo => PhotoViewerPage.route(file, title, source: source),
    });

/// Opens the system share sheet for [media]: send it in a chat, post it as
/// a WhatsApp status, share it to Instagram, and so on.
Future<void> shareSavedMedia(BuildContext context, SavedMedia media) async {
  final messenger = ScaffoldMessenger.of(context);
  final shared = await ServicesScope.of(context).fileSharer.shareFile(media.file.path);
  if (!shared) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not share this file.')));
  }
}

void playSavedMedia(BuildContext context, SavedMedia media) => openMedia(
      context,
      file: media.file,
      kind: media.kind,
      title: media.displayTitle,
      source: media.source,
    );

/// Sliver grid of videos saved in one of the app collections, with play,
/// open-in-Instagram and remove actions.
class SavedMediaGrid extends StatelessWidget {
  const SavedMediaGrid({super.key, required this.items});

  final List<SavedMedia> items;

  @override
  Widget build(BuildContext context) {
    return SliverGrid.builder(
      gridDelegate: videoGridDelegate(context),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final media = items[index];
        return VideoTile(
          key: ValueKey(media.file.path),
          source: media.source,
          kind: media.kind,
          file: media.file,
          sizeBytes: media.sizeBytes,
          modified: media.modified,
          title: media.displayTitle,
          subtitle: media.source == MediaSource.whatsapp
              ? '${media.kind.label} • ${formatBytes(media.sizeBytes)}'
              : '${formatBytes(media.sizeBytes)} • ${formatShortDate(media.modified)}',
          onTap: () => playSavedMedia(context, media),
          action: SavedMediaMenu(media: media),
        );
      },
    );
  }
}

/// Asks for confirmation, then removes [media] from its collection.
Future<void> confirmRemove(BuildContext context, SavedMedia media) async {
  final library = ServicesScope.of(context).mediaLibrary;
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Remove from collection?'),
        content: const Text(
          'The video is removed from this app. The copy in your phone gallery is kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      );
    },
  );
  if (confirmed != true) return;
  try {
    await library.delete(media);
    messenger.showSnackBar(const SnackBar(content: Text('Removed from collection')));
  } on AppException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

enum _MenuAction { play, share, openInstagram, remove }

/// "⋮" menu of a saved video.
class SavedMediaMenu extends StatelessWidget {
  const SavedMediaMenu({super.key, required this.media});

  final SavedMedia media;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_MenuAction>(
      tooltip: 'More options',
      icon: const Icon(Icons.more_vert, color: Colors.white),
      onSelected: (action) => switch (action) {
        _MenuAction.play => playSavedMedia(context, media),
        _MenuAction.share => shareSavedMedia(context, media),
        _MenuAction.openInstagram => openInInstagram(context, media),
        _MenuAction.remove => confirmRemove(context, media),
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _MenuAction.play,
          child: media.kind == MediaKind.photo
              ? const ListTile(leading: Icon(Icons.photo_outlined), title: Text('View'))
              : const ListTile(leading: Icon(Icons.play_arrow_rounded), title: Text('Play')),
        ),
        const PopupMenuItem(
          value: _MenuAction.share,
          child: ListTile(leading: Icon(Icons.share_rounded), title: Text('Share')),
        ),
        if (media.instagramPostUri != null)
          const PopupMenuItem(
            value: _MenuAction.openInstagram,
            child: ListTile(
              leading: BrandLogo(MediaSource.instagram, size: 22),
              title: Text('Open in Instagram'),
            ),
          ),
        const PopupMenuItem(
          value: _MenuAction.remove,
          child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Remove')),
        ),
      ],
    );
  }
}

/// Section title with an item counter, e.g. "Instagram collection · 3".
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
        if (count > 0)
          Chip(
            label: Text('$count'),
            visualDensity: VisualDensity.compact,
            side: BorderSide.none,
          ),
      ],
    );
  }
}
