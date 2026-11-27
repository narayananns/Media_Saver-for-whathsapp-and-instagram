import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/instagram_download_controller.dart';
import '../../core/formatters.dart';
import '../../core/instagram_url.dart';
import '../../core/responsive.dart';
import '../../models/media.dart';
import '../../services/app_services.dart';
import '../../services/media_library.dart';
import '../../services/shared_link_service.dart';
import '../player/inline_video_player.dart';
import '../theme.dart';
import '../keyboard.dart';
import '../widgets/brand_logo.dart';
import '../widgets/empty_state.dart';
import '../widgets/media_grids.dart';

/// Instagram tab: link form (with the downloaded video right below it) on
/// top, the Instagram collection underneath.
class InstagramTab extends StatefulWidget {
  const InstagramTab({super.key, this.tabIndex = 0});

  /// Position in the home [TabBar]; used to pause playback when hidden.
  final int tabIndex;

  @override
  State<InstagramTab> createState() => _InstagramTabState();
}

class _InstagramTabState extends State<InstagramTab>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  InstagramDownloadController? _controller;
  late MediaLibrary _library;
  TabController? _tabs;
  final ValueNotifier<bool> _visible = ValueNotifier(true);
  final TextEditingController _linkField = TextEditingController();
  StreamSubscription<String>? _sharedLinks;
  bool _appInForeground = true;

  /// Instagram link found on the clipboard, offered as a one-tap download.
  String? _clipboardLink;

  /// Clipboard links already offered and acted on (downloaded or dismissed),
  /// so the same link is never suggested twice.
  final Set<String> _handledLinks = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _linkField.addListener(_onLinkFieldChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.maybeOf(context);
    if (tabs != _tabs) {
      _tabs?.removeListener(_onTabChanged);
      _tabs = tabs?..addListener(_onTabChanged);
      _visible.value = tabs == null || tabs.index == widget.tabIndex;
    }
    if (_controller != null) return;
    final services = ServicesScope.of(context);
    _library = services.mediaLibrary;
    _controller = InstagramDownloadController(
      extractor: services.instagramExtractor,
      downloader: services.videoDownloader,
      library: _library,
    );
    _sharedLinks = services.sharedLinks.links.listen(_onSharedLink);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _library.refresh(MediaSource.instagram);
      final launchLink = await services.sharedLinks.initialLink();
      if (!mounted) return;
      if (launchLink != null) {
        _onSharedLink(launchLink);
      } else {
        unawaited(_checkClipboard());
      }
    });
  }

  void _onTabChanged() {
    _visible.value = _tabs!.index == widget.tabIndex;
    if (_visible.value) unawaited(_checkClipboard());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
    if (_appInForeground) unawaited(_checkClipboard());
  }

  /// A link shared to the app (Instagram → Share → Media Saver): show the
  /// Instagram tab and start downloading right away.
  void _onSharedLink(String link) {
    if (!mounted) return;
    _tabs?.animateTo(widget.tabIndex);
    _handledLinks.add(link);
    _startDownload(link);
  }

  void _startDownload(String link) {
    final controller = _controller!;
    if (controller.isBusy) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please wait for the current download to finish.'),
      ));
      return;
    }
    dismissKeyboard();
    _linkField.text = link;
    setState(() => _clipboardLink = null);
    controller.download(link);
  }

  /// Offers an Instagram link from the clipboard when the user comes to the
  /// app to download it. Only checked while the tab is visible, the field is
  /// empty and nothing is downloading, and never for a link that was
  /// already offered or is already in the collection.
  Future<void> _checkClipboard() async {
    final controller = _controller;
    if (!mounted || controller == null || !_visible.value || !_appInForeground) return;
    if (controller.isBusy || _linkField.text.trim().isNotEmpty) return;
    try {
      if (!await Clipboard.hasStrings()) return;
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      final link = text == null ? null : extractInstagramLink(text);
      if (!mounted || link == null || link == _clipboardLink) return;
      if (_handledLinks.contains(link) || _isInCollection(link)) return;
      setState(() => _clipboardLink = link);
    } on Exception catch (e) {
      // PlatformException / MissingPluginException: no clipboard access.
      debugPrint('Clipboard not available: $e');
    }
  }

  bool _isInCollection(String link) {
    final parsed = InstagramUrl.tryParse(link);
    if (parsed == null || parsed.isShareLink) return false;
    return _library.items(MediaSource.instagram).any(
        (m) => InstagramDownloadController.isFileFor(m.name, parsed.shortcode));
  }

  void _onLinkFieldChanged() {
    // Typing or pasting a link makes the suggestion redundant.
    if (_clipboardLink != null && _linkField.text.trim().isNotEmpty) {
      setState(() => _clipboardLink = null);
    }
  }

  void _dismissSuggestion() {
    final link = _clipboardLink;
    if (link == null) return;
    _handledLinks.add(link);
    setState(() => _clipboardLink = null);
  }

  void _downloadSuggestion() {
    final link = _clipboardLink;
    if (link == null) return;
    _handledLinks.add(link);
    _startDownload(link);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs?.removeListener(_onTabChanged);
    unawaited(_sharedLinks?.cancel());
    _linkField.dispose();
    _visible.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final responsive = Responsive.of(context);
    final formPadding = responsive.sidePadding(responsive.maxFormWidth);
    final gridPadding = responsive.sidePadding(responsive.maxContentWidth);

    return ListenableBuilder(
      listenable: _library,
      builder: (context, _) {
        final items = _library.items(MediaSource.instagram);
        return RefreshIndicator(
          onRefresh: () => _library.refresh(MediaSource.instagram),
          child: CustomScrollView(
            key: const PageStorageKey('instagram-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(formPadding, 20, formPadding, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        alignment: Alignment.topCenter,
                        child: _clipboardLink == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: ClipboardLinkBanner(
                                  link: _clipboardLink!,
                                  onDownload: _downloadSuggestion,
                                  onDismiss: _dismissSuggestion,
                                ),
                              ),
                      ),
                      InstagramDownloadCard(
                        controller: _controller!,
                        visible: _visible,
                        urlController: _linkField,
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(gridPadding, 20, gridPadding, 12),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(title: 'Instagram collection', count: items.length),
                ),
              ),
              if (items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    leading: BrandLogo(
                      MediaSource.instagram,
                      size: 64,
                      style: BrandLogoStyle.badge,
                    ),
                    title: 'No Instagram videos yet',
                    message: 'Videos you download appear here and in your phone gallery.',
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gridPadding, 0, gridPadding, 24),
                  sliver: SavedMediaGrid(items: items),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Link field, Download button, progress, and the downloaded video.
class InstagramDownloadCard extends StatefulWidget {
  const InstagramDownloadCard({
    super.key,
    required this.controller,
    this.visible,
    this.urlController,
  });

  final InstagramDownloadController controller;

  /// Owner of the link text, so shared/suggested links can fill the field.
  /// When null the card manages its own.
  final TextEditingController? urlController;

  /// False while the Instagram tab is not on screen.
  final ValueListenable<bool>? visible;

  static const Key urlFieldKey = Key('instagram-url-field');
  static const Key downloadButtonKey = Key('instagram-download-button');
  static const Key resultKey = Key('instagram-result');
  static const Key errorKey = Key('instagram-error');

  @override
  State<InstagramDownloadCard> createState() => _InstagramDownloadCardState();
}

class _InstagramDownloadCardState extends State<InstagramDownloadCard> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _ownController;

  TextEditingController get _urlController =>
      widget.urlController ?? (_ownController ??= TextEditingController());

  InstagramDownloadController get _controller => widget.controller;

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    _urlController.text = text;
    _controller.clearError();
    _formKey.currentState?.validate();
  }

  void _submit() {
    dismissKeyboard();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _controller.download(_urlController.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final busy = _controller.isBusy;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _CardHeader(),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: InstagramDownloadCard.urlFieldKey,
                    controller: _urlController,
                    enabled: !busy,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: InstagramUrl.validate,
                    onChanged: (_) => _controller.clearError(),
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Instagram link',
                      hintText: 'https://www.instagram.com/reel/…',
                      prefixIcon: const Icon(Icons.link_rounded),
                      suffixIcon: IconButton(
                        tooltip: 'Paste',
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: busy ? null : _paste,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: InstagramDownloadCard.downloadButtonKey,
                    style: AppTheme.primaryButtonStyle,
                    onPressed: busy ? null : _submit,
                    icon: busy
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        : const Icon(Icons.download_rounded),
                    label: Text(busy ? 'Downloading…' : 'Download'),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    child: _status(context),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _status(BuildContext context) {
    final theme = Theme.of(context);
    Widget progress(String label, {double? value}) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(
                value: value,
                borderRadius: BorderRadius.circular(4),
                minHeight: 6,
              ),
              const SizedBox(height: 8),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        );

    final latest = _controller.latest;
    return switch (_controller.phase) {
      DownloadPhase.resolving => progress('Finding video…'),
      DownloadPhase.downloading => progress(
          _controller.progress == null
              ? 'Downloading…'
              : 'Downloading… ${(_controller.progress! * 100).round()}%',
          value: _controller.progress,
        ),
      DownloadPhase.saving => progress('Saving to your device…'),
      DownloadPhase.failed => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: _ErrorBanner(message: _controller.error ?? 'Download failed'),
        ),
      DownloadPhase.completed when latest != null => _DownloadedVideo(
          key: InstagramDownloadCard.resultKey,
          media: latest,
          alreadySaved: _controller.wasAlreadySaved,
          galleryWarning: _controller.galleryWarning,
          visible: widget.visible,
          onClose: _controller.dismissLatest,
        ),
      _ => const SizedBox(width: double.infinity),
    };
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const BrandLogo(MediaSource.instagram, size: 44, style: BrandLogoStyle.badge),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Download Instagram video',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('Paste a link to a public post, reel or IGTV video.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The video that was just downloaded (or found in the collection), playable
/// in place, with a link back to the post on Instagram.
class _DownloadedVideo extends StatelessWidget {
  const _DownloadedVideo({
    super.key,
    required this.media,
    required this.alreadySaved,
    required this.galleryWarning,
    required this.visible,
    required this.onClose,
  });

  final SavedMedia media;
  final bool alreadySaved;
  final String? galleryWarning;
  final ValueListenable<bool>? visible;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.6;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(media.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      alreadySaved
                          ? 'Already in your collection • ${formatBytes(media.sizeBytes)}'
                          : formatBytes(media.sizeBytes),
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close preview',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InlineVideoPlayer(media: media, active: visible, maxHeight: maxHeight.clamp(160, 520)),
          if (galleryWarning != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: scheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(galleryWarning!,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              // Share keeps its natural width; Open in Instagram takes the rest,
              // so neither label wraps on narrow phones.
              OutlinedButton.icon(
                onPressed: () => shareSavedMedia(context, media),
                icon: const Icon(Icons.share_rounded, size: 20),
                label: const Text('Share', maxLines: 1, softWrap: false),
              ),
              if (media.instagramPostUri != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => openInInstagram(context, media),
                    icon: const BrandLogo(MediaSource.instagram, size: 20),
                    label: const Text(
                      'Open in Instagram',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: InstagramDownloadCard.errorKey,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: TextStyle(color: scheme.onErrorContainer))),
        ],
      ),
    );
  }
}

/// "Instagram link copied — Download?" suggestion shown above the form.
class ClipboardLinkBanner extends StatelessWidget {
  const ClipboardLinkBanner({
    super.key = bannerKey,
    required this.link,
    required this.onDownload,
    required this.onDismiss,
  });

  static const Key bannerKey = Key('clipboard-link-banner');

  final String link;
  final VoidCallback onDownload;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = InstagramUrl.tryParse(link)?.shortcode ?? link;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            const BrandLogo(MediaSource.instagram, size: 36, style: BrandLogoStyle.badge),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Link copied',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700, color: scheme.onSecondaryContainer)),
                  Text(code,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSecondaryContainer)),
                ],
              ),
            ),
            FilledButton(onPressed: onDownload, child: const Text('Download')),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: onDismiss,
              icon: Icon(Icons.close_rounded, color: scheme.onSecondaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
