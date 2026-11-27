import 'package:flutter/material.dart';

import '../../controllers/whatsapp_controller.dart';
import '../../core/app_exception.dart';
import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../models/media.dart';
import '../../services/app_services.dart';
import '../../services/media_library.dart';
import '../widgets/brand_logo.dart';
import 'status_access_guide.dart';
import '../widgets/empty_state.dart';
import '../widgets/media_grids.dart';
import '../widgets/video_tile.dart';

enum _WhatsAppSection { statuses, saved }

/// WhatsApp tab: viewed statuses available to save, and the WhatsApp
/// collection of statuses already saved.
class WhatsAppTab extends StatefulWidget {
  const WhatsAppTab({super.key, this.tabIndex = 1});

  /// Position in the home [TabBar]; statuses auto-refresh only while the
  /// tab is visible.
  final int tabIndex;

  static const Key statusesSegmentKey = Key('whatsapp-statuses-segment');
  static const Key savedSegmentKey = Key('whatsapp-saved-segment');

  static Key filterKey(StatusFilter filter) =>
      Key('status-filter-${filter.name}');

  @override
  State<WhatsAppTab> createState() => _WhatsAppTabState();
}

class _WhatsAppTabState extends State<WhatsAppTab>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  WhatsAppController? _controller;
  late MediaLibrary _library;
  _WhatsAppSection _section = _WhatsAppSection.statuses;
  TabController? _tabs;
  bool _appInForeground = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.maybeOf(context);
    if (tabs != _tabs) {
      _tabs?.removeListener(_updateAutoRefresh);
      _tabs = tabs?..addListener(_updateAutoRefresh);
    }
    if (_controller != null) return;
    final services = ServicesScope.of(context);
    _library = services.mediaLibrary;
    _controller = WhatsAppController(
      service: services.whatsAppStatusService,
      permission: services.storagePermission,
      library: _library,
    );
    // Start loading after the first frame so listeners are never notified
    // while the tree is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _library.refresh(MediaSource.whatsapp);
      await _controller!.initialize();
      if (mounted) _updateAutoRefresh();
    });
  }

  bool get _tabVisible => _tabs == null || _tabs!.index == widget.tabIndex;

  /// Statuses refresh automatically (folder watching + periodic re-scan)
  /// while this tab is on screen and the app is in the foreground, so a
  /// status watched in WhatsApp shows up without any manual refresh.
  void _updateAutoRefresh() {
    final controller = _controller;
    if (controller == null) return;
    if (_tabVisible && _appInForeground) {
      controller.startAutoRefresh();
    } else {
      controller.stopAutoRefresh();
    }
  }

  /// Re-check access when the user comes back from the settings screen, and
  /// pick up statuses viewed in WhatsApp meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller!;
    _appInForeground = state == AppLifecycleState.resumed;
    if (_appInForeground &&
        controller.state == WhatsAppViewState.permissionRequired) {
      controller.initialize().then((_) {
        if (mounted) _updateAutoRefresh();
      });
      return;
    }
    // Restarting auto refresh also rescans immediately.
    controller.stopAutoRefresh();
    _updateAutoRefresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs?.removeListener(_updateAutoRefresh);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final responsive = Responsive.of(context);
    final padding = responsive.sidePadding(responsive.maxFormWidth);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 16, padding, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<_WhatsAppSection>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _WhatsAppSection.statuses,
                  icon: Icon(Icons.auto_awesome_motion_outlined),
                  label: Text('Statuses', key: WhatsAppTab.statusesSegmentKey),
                ),
                ButtonSegment(
                  value: _WhatsAppSection.saved,
                  icon: Icon(Icons.collections_outlined),
                  label: Text('Saved', key: WhatsAppTab.savedSegmentKey),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _section.index,
            children: [
              _StatusesView(controller: _controller!),
              _SavedView(library: _library),
            ],
          ),
        ),
      ],
    );
  }
}

/// Opens WhatsApp so the user can watch statuses, then come back.
Future<void> openWhatsApp(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await ServicesScope.of(context).appLauncher.openWhatsApp();
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text('WhatsApp is not installed on this phone.')),
    );
  }
}

class _StatusesView extends StatelessWidget {
  const _StatusesView({required this.controller});

  final WhatsAppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => switch (controller.state) {
        WhatsAppViewState.initial || WhatsAppViewState.loading => const Center(
          child: CircularProgressIndicator(),
        ),
        WhatsAppViewState.unsupported => const EmptyState(
          icon: Icons.phone_android_rounded,
          title: 'Not available on this device',
          message:
              'Saving WhatsApp statuses is only possible on Android, where WhatsApp stores viewed statuses on the phone.',
        ),
        WhatsAppViewState.permissionRequired => StatusAccessGuide(
          permanentlyDenied: controller.permanentlyDenied,
          onAllow: controller.requestPermission,
          onOpenSettings: controller.openSettings,
        ),
        WhatsAppViewState.folderMissing => _refreshable(
          EmptyState(
            leading: const BrandLogo(
              MediaSource.whatsapp,
              size: 64,
              style: BrandLogoStyle.badge,
            ),
            title: 'No WhatsApp statuses found',
            message:
                'Make sure WhatsApp is installed and watch a status there. It will appear here automatically.',
            actionLabel: 'Open WhatsApp',
            onAction: () => openWhatsApp(context),
          ),
        ),
        WhatsAppViewState.error => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not load statuses',
          message: controller.error ?? 'Unknown error',
          actionLabel: 'Try again',
          onAction: controller.load,
        ),
        WhatsAppViewState.ready =>
          controller.statuses.isEmpty
              ? _refreshable(
                  EmptyState(
                    leading: const BrandLogo(
                      MediaSource.whatsapp,
                      size: 64,
                      style: BrandLogoStyle.badge,
                    ),
                    title: 'No statuses yet',
                    message:
                        'Watch a status in WhatsApp and it will appear here automatically.',
                    actionLabel: 'Open WhatsApp',
                    onAction: () => openWhatsApp(context),
                  ),
                )
              : _StatusGrid(controller: controller),
      },
    );
  }

  Widget _refreshable(Widget child) => RefreshIndicator(
    onRefresh: controller.load,
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
    ),
  );
}

class _StatusGrid extends StatelessWidget {
  const _StatusGrid({required this.controller});

  final WhatsAppController controller;

  Future<void> _save(BuildContext context, WhatsAppStatus status) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await controller.save(status);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.savedToGallery
                ? 'Status saved to your gallery and WhatsApp collection.'
                : 'Status saved in the app. ${result.galleryError}',
          ),
        ),
      );
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive.of(context);
    final padding = responsive.sidePadding(responsive.maxContentWidth);
    final statuses = controller.visibleStatuses;
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: controller.load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(padding, 8, padding, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: 'Recent statuses',
                    count: controller.statuses.length,
                  ),
                  Text(
                    'New statuses you watch in WhatsApp appear here automatically. '
                    'WhatsApp does not share who posted a status.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _FilterChips(controller: controller),
                ],
              ),
            ),
          ),
          if (statuses.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: controller.filter == StatusFilter.photos
                    ? Icons.photo_outlined
                    : Icons.videocam_outlined,
                title: controller.filter == StatusFilter.photos
                    ? 'No photo statuses'
                    : 'No video statuses',
                message:
                    'Statuses of this type that you watch in WhatsApp appear here.',
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 0, padding, 24),
              sliver: SliverGrid.builder(
                gridDelegate: videoGridDelegate(context),
                itemCount: statuses.length,
                itemBuilder: (context, index) {
                  final status = statuses[index];
                  final saved = controller.isSaved(status);
                  final isNew = controller.isNew(status);
                  return VideoTile(
                    key: ValueKey(status.file.path),
                    source: MediaSource.whatsapp,
                    kind: status.kind,
                    file: status.file,
                    sizeBytes: status.sizeBytes,
                    modified: status.modified,
                    title: formatRelative(status.seenAt),
                    subtitle:
                        '${status.kind.label} • ${formatBytes(status.sizeBytes)}',
                    badge: saved ? 'Saved' : (isNew ? 'New' : null),
                    badgeIcon: saved
                        ? Icons.check_circle
                        : Icons.fiber_new_rounded,
                    onTap: () => openMedia(
                      context,
                      file: status.file,
                      kind: status.kind,
                      title: 'WhatsApp status',
                      source: MediaSource.whatsapp,
                    ),
                    action: _SaveButton(
                      key: Key('save-${status.name}'),
                      saving: controller.isSaving(status),
                      saved: saved,
                      onSave: () => _save(context, status),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.controller});

  final WhatsAppController controller;

  static const _labels = {
    StatusFilter.all: 'All',
    StatusFilter.videos: 'Videos',
    StatusFilter.photos: 'Photos',
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final filter in StatusFilter.values)
          ChoiceChip(
            key: WhatsAppTab.filterKey(filter),
            label: Text('${_labels[filter]} (${controller.countOf(filter)})'),
            selected: controller.filter == filter,
            showCheckmark: false,
            onSelected: (_) => controller.setFilter(filter),
          ),
      ],
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({
    super.key,
    required this.saving,
    required this.saved,
    required this.onSave,
  });

  final bool saving;
  final bool saved;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    if (saving) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    return IconButton.filledTonal(
      tooltip: saved ? 'Saved' : 'Download',
      onPressed: saved ? null : onSave,
      icon: Icon(saved ? Icons.check_rounded : Icons.download_rounded),
    );
  }
}

class _SavedView extends StatelessWidget {
  const _SavedView({required this.library});

  final MediaLibrary library;

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive.of(context);
    final padding = responsive.sidePadding(responsive.maxContentWidth);
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final items = library.items(MediaSource.whatsapp);
        return RefreshIndicator(
          onRefresh: () => library.refresh(MediaSource.whatsapp),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padding, 8, padding, 12),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title: 'WhatsApp collection',
                    count: items.length,
                  ),
                ),
              ),
              if (items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    leading: BrandLogo(
                      MediaSource.whatsapp,
                      size: 64,
                      style: BrandLogoStyle.badge,
                    ),
                    title: 'No saved statuses yet',
                    message:
                        'Photos and videos you save appear here and in your phone gallery.',
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(padding, 0, padding, 24),
                  sliver: SavedMediaGrid(items: items),
                ),
            ],
          ),
        );
      },
    );
  }
}
