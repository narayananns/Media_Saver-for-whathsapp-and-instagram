import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_exception.dart';
import '../models/media.dart';
import '../services/media_library.dart';
import '../services/whatsapp/storage_permission.dart';
import '../services/whatsapp/whatsapp_status_service.dart';

enum WhatsAppViewState {
  initial,
  loading,
  permissionRequired,
  unsupported,
  folderMissing,
  ready,
  error,
}

/// Which statuses are listed.
enum StatusFilter { all, videos, photos }

/// Loads the statuses WhatsApp stored on the device, keeps the list up to
/// date while it is on screen, and saves the ones the user picks into the
/// WhatsApp collection and the device gallery.
class WhatsAppController extends ChangeNotifier {
  WhatsAppController({
    required this._service,
    required this._permission,
    required this._library,
    this.pollInterval = const Duration(seconds: 4),
    this.watchDebounce = const Duration(milliseconds: 400),
  }) {
    _library.addListener(_notify);
  }

  final WhatsAppStatusService _service;
  final StoragePermission _permission;
  final MediaLibrary _library;

  /// Fallback re-scan interval while auto refresh is on. File watching is
  /// not delivered reliably for other apps' folders on every Android
  /// version, so a cheap periodic scan guarantees new statuses show up.
  final Duration pollInterval;

  /// Groups bursts of file events (WhatsApp writes a file in chunks).
  final Duration watchDebounce;

  WhatsAppViewState _state = WhatsAppViewState.initial;
  List<WhatsAppStatus> _statuses = const [];
  StatusFilter _filter = StatusFilter.all;
  String? _error;
  bool _permanentlyDenied = false;
  final Set<String> _saving = {};
  Set<String>? _initialNames;
  String _signature = '';
  bool _loading = false;
  bool _reloadQueued = false;
  bool _disposed = false;

  bool _autoRefresh = false;
  Timer? _pollTimer;
  Timer? _debounceTimer;
  StreamSubscription<void>? _watchSubscription;

  WhatsAppViewState get state => _state;

  /// All statuses, most recently received first.
  List<WhatsAppStatus> get statuses => _statuses;

  StatusFilter get filter => _filter;

  /// Statuses matching [filter].
  List<WhatsAppStatus> get visibleStatuses => switch (_filter) {
        StatusFilter.all => _statuses,
        StatusFilter.videos => _statuses.where((s) => s.kind == MediaKind.video).toList(),
        StatusFilter.photos => _statuses.where((s) => s.kind == MediaKind.photo).toList(),
      };

  int countOf(StatusFilter filter) => switch (filter) {
        StatusFilter.all => _statuses.length,
        StatusFilter.videos => _statuses.where((s) => s.kind == MediaKind.video).length,
        StatusFilter.photos => _statuses.where((s) => s.kind == MediaKind.photo).length,
      };

  String? get error => _error;

  /// When true the system dialog will not show again; the user must enable
  /// access from the app settings screen.
  bool get permanentlyDenied => _permanentlyDenied;

  bool get isAutoRefreshing => _autoRefresh;

  bool isSaving(WhatsAppStatus status) => _saving.contains(status.name);

  bool isSaved(WhatsAppStatus status) =>
      _library.containsName(MediaSource.whatsapp, status.savedFileName);

  /// True for statuses that arrived after the list was first shown.
  bool isNew(WhatsAppStatus status) =>
      _initialNames != null && !_initialNames!.contains(status.name);

  void setFilter(StatusFilter filter) {
    if (filter == _filter) return;
    _filter = filter;
    _notify();
  }

  Future<void> initialize() async {
    _setState(WhatsAppViewState.loading);
    await _applyAccess(await _permission.check());
  }

  Future<void> requestPermission() async {
    await _applyAccess(await _permission.request());
  }

  Future<void> openSettings() => _permission.openSettings();

  Future<void> _applyAccess(StorageAccess access) async {
    switch (access) {
      case StorageAccess.granted:
        await load();
      case StorageAccess.unsupported:
        _setState(WhatsAppViewState.unsupported);
      case StorageAccess.denied:
      case StorageAccess.permanentlyDenied:
        _permanentlyDenied = access == StorageAccess.permanentlyDenied;
        _setState(WhatsAppViewState.permissionRequired);
    }
  }

  /// Scans the status folders. Shows a spinner only for the first load;
  /// later loads update the list in place and notify only on changes.
  Future<void> load() async {
    if (_loading) {
      _reloadQueued = true;
      return;
    }
    _loading = true;
    final firstLoad = _state != WhatsAppViewState.ready &&
        _state != WhatsAppViewState.folderMissing;
    if (firstLoad && _statuses.isEmpty) _setState(WhatsAppViewState.loading);
    try {
      final result = await _service.scanStatuses();
      if (_disposed) return;
      if (!_library.isLoaded(MediaSource.whatsapp)) {
        await _library.refresh(MediaSource.whatsapp);
      }
      final nextState =
          result.folderFound ? WhatsAppViewState.ready : WhatsAppViewState.folderMissing;
      final signature = _signatureOf(result.statuses);
      if (result.folderFound) {
        _initialNames ??= result.statuses.map((s) => s.name).toSet();
      }
      final changed = signature != _signature || nextState != _state || _error != null;
      _statuses = result.statuses;
      _signature = signature;
      _error = null;
      _state = nextState;
      if (changed) _notify();
      _restartWatcherIfNeeded();
    } on AppException catch (e) {
      _error = e.message;
      _setState(WhatsAppViewState.error);
    } finally {
      _loading = false;
      if (_reloadQueued && !_disposed) {
        _reloadQueued = false;
        unawaited(load());
      }
    }
  }

  /// Keeps the list current while the WhatsApp tab is visible and the app
  /// is in the foreground: reloads now, then on every folder change and on
  /// a slow timer as a fallback.
  void startAutoRefresh() {
    if (_disposed || _autoRefresh) return;
    _autoRefresh = true;
    if (_canRefresh) unawaited(load());
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (_canRefresh) unawaited(load());
    });
    _listenForChanges();
  }

  void stopAutoRefresh() {
    _autoRefresh = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    unawaited(_watchSubscription?.cancel());
    _watchSubscription = null;
  }

  bool get _canRefresh =>
      _state == WhatsAppViewState.ready || _state == WhatsAppViewState.folderMissing;

  bool _watchingFolder = false;

  void _listenForChanges() {
    unawaited(_watchSubscription?.cancel());
    _watchingFolder = _state == WhatsAppViewState.ready;
    _watchSubscription = _service.changes().listen((_) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(watchDebounce, () {
        if (_canRefresh) unawaited(load());
      });
    });
  }

  /// Watching only covers folders that exist; start watching once WhatsApp
  /// creates its folder.
  void _restartWatcherIfNeeded() {
    if (_autoRefresh && !_watchingFolder && _state == WhatsAppViewState.ready) {
      _listenForChanges();
    }
  }

  /// Saves [status]; throws [AppException] if the in-app copy fails.
  Future<SaveResult> save(WhatsAppStatus status) async {
    _saving.add(status.name);
    _notify();
    try {
      return await _library.save(
        status.file,
        MediaSource.whatsapp,
        fileName: status.savedFileName,
      );
    } finally {
      _saving.remove(status.name);
      _notify();
    }
  }

  static String _signatureOf(List<WhatsAppStatus> statuses) => statuses
      .map((s) => '${s.name}|${s.sizeBytes}|${s.modified.millisecondsSinceEpoch}')
      .join(',');

  void _setState(WhatsAppViewState state) {
    _state = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopAutoRefresh();
    _library.removeListener(_notify);
    super.dispose();
  }
}
