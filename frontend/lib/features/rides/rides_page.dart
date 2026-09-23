import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'ride_catalog_store.dart';
import 'ride_list_tile.dart';
import 'ride_selection.dart';
import 'ride_sync_watcher.dart';
import 'rides_filter.dart';
import 'rides_filter_drawer.dart';
import 'rides_filter_store.dart';
import '../stories/story_detail_page.dart';
import '../stories/story_picker_sheet.dart';

class RidesPage extends StatefulWidget {
  const RidesPage({
    super.key,
    required this.onViewRide,
    this.onSelectionCountChanged,
  });

  final void Function(ActivityListItem item) onViewRide;
  final ValueChanged<int>? onSelectionCountChanged;

  @override
  State<RidesPage> createState() => RidesPageState();
}

class RidesPageState extends State<RidesPage> {
  final ActivityApiService _api = ActivityApiService();
  final ScrollController _scroll = ScrollController();
  final RidesFilterStore _filters = RidesFilterStore.instance;
  final RideCatalogStore _catalog = RideCatalogStore.instance;

  final List<ActivityListItem> _items = [];
  String? _nextCursor;
  int _total = 0;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;
  final RideSelection _selection = RideSelection();
  bool _selecting = false;

  RidesFilter get _filter => _filters.filter;

  int get selectedCount => _selection.selectedCount(_total);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    AuthService.loginListenable.addListener(_onAuthChanged);
    RideMapRefresh.tick.addListener(_onRidesChanged);
    _filters.addListener(_onFilterChanged);
    _catalog.addListener(_onCatalog);
    RideSyncWatcher.instance.addListener(_onSyncProgress);
    _syncFromCatalog();
    unawaited(_catalog.hydrate());
  }

  @override
  void dispose() {
    _scroll.dispose();
    AuthService.loginListenable.removeListener(_onAuthChanged);
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    _filters.removeListener(_onFilterChanged);
    _catalog.removeListener(_onCatalog);
    RideSyncWatcher.instance.removeListener(_onSyncProgress);
    super.dispose();
  }

  void _onSyncProgress() {
    if (mounted) setState(() {});
  }

  void openFilter() {
    unawaited(RidesFilterDrawer.show(context));
  }

  Future<void> addToStory() async {
    if (selectedCount <= 0) return;
    final assigned = await StoryPickerSheet.show(context);
    if (assigned == null || !mounted) return;
    try {
      final payload = _selection.toAssignPayload(
        filters: _filter.toAssignFilters(),
      );
      final result = await ApiService().assignActivities(
        storyId: assigned,
        payload: payload,
      );
      final count = (result['assigned'] as num?)?.toInt() ?? selectedCount;
      _selection.clear();
      _selecting = false;
      _notifySelection();
      RideMapRefresh.notify();
      StoryCatalogRefresh.notify(storyId: assigned, dropMap: true);
      _toast('Added $count ${count == 1 ? 'ride' : 'rides'} to travel');
    } catch (e) {
      _toast(e.toString());
    }
  }

  void _notifySelection() {
    widget.onSelectionCountChanged?.call(selectedCount);
    if (mounted) setState(() {});
  }

  void _toggleSelect(String id) {
    _selection.toggle(id);
    if (_selection.selectAllMatchingFilter &&
        _selection.selectedCount(_total) <= 0) {
      _selection.clear();
    }
    _notifySelection();
  }

  void _startSelecting() {
    setState(() => _selecting = true);
  }

  void _selectAllMatching() {
    _selection.selectAll();
    _selecting = true;
    _notifySelection();
  }

  void _clearSelection() {
    _selection.clear();
    _selecting = false;
    _notifySelection();
  }

  Future<void> upload() async {
    if (!AuthService.isLoggedIn) {
      _toast('Sign in to upload a GPX file');
      return;
    }
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['gpx', 'zip'],
        allowMultiple: false,
      );
      final path = picked?.files.single.path;
      if (path == null) return;
      final result = await _api.uploadGpx(File(path), provider: 'upload');
      final imported = result['imported'] ?? 0;
      final duplicates = result['duplicates'] ?? 0;
      _toast('Imported $imported · $duplicates duplicates skipped');
      RideMapRefresh.notify();
    } catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> sync() async {
    if (!AuthService.isLoggedIn) {
      _toast('Sign in to sync rides');
      return;
    }
    try {
      await RideSyncWatcher.instance.reload(silent: true);
      final watcher = RideSyncWatcher.instance;
      final started = <String>[];
      for (final item in watcher.integrations) {
        final account = item['account'] as Map<String, dynamic>? ?? {};
        final provider = '${account['provider'] ?? ''}';
        final connected = account['connected'] == true;
        final configured = account['configured'] != false;
        if ((provider == 'strava' || provider == 'komoot') &&
            connected &&
            configured) {
          await watcher.startProviderSync(provider);
          started.add(provider);
        }
      }
      if (watcher.appleHealthConnected) {
        unawaited(watcher.syncAppleHealth());
        started.add('Apple Health');
      }
      if (started.isEmpty) {
        _toast('Connect Strava, Komoot, or Apple Health in Settings first');
        return;
      }
      _toast('Sync started for ${started.join(' & ')}');
    } catch (e) {
      _toast(e.toString());
    }
  }

  void _onAuthChanged() {
    unawaited(_filters.refreshFacets());
  }

  void _onRidesChanged() {
    if (!AuthService.isLoggedIn) return;
    unawaited(_filters.refreshFacets());
  }

  void _onCatalog() {
    if (!mounted) return;
    _syncFromCatalog();
  }

  void _syncFromCatalog() {
    if (!AuthService.isLoggedIn) {
      _selection.clear();
      _selecting = false;
      widget.onSelectionCountChanged?.call(0);
      setState(() {
        _items.clear();
        _nextCursor = null;
        _total = 0;
        _error = null;
      });
      return;
    }
    setState(() {
      _items
        ..clear()
        ..addAll(_catalog.listItems);
      _nextCursor = _catalog.nextCursor;
      _total = _catalog.total;
      _error = _catalog.listError;
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || _nextCursor == null) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 420) {
      _loadMore();
    }
  }

  void _onFilterChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _reload({required bool reset, bool silent = false}) async {
    if (!AuthService.isLoggedIn) {
      if (!mounted) return;
      _syncFromCatalog();
      return;
    }
    if (reset) {
      await _catalog.refreshList();
      return;
    }
    final id = ++_requestId;
    final query = _filter.toQueryParameters();
    try {
      final page = await _api.listActivities(
        cursor: _nextCursor,
        filters: query,
      );
      if (!mounted || id != _requestId) return;
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ActivityListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      setState(() {
        _items.addAll(items);
        _nextCursor = page['next_cursor'] as String?;
        _total = (page['total'] as num?)?.toInt() ?? _items.length;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loadingMore = false;
        if (_items.isEmpty) _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _nextCursor == null) return;
    setState(() => _loadingMore = true);
    await _reload(reset: false, silent: true);
  }

  void _toast(String message) {
    if (!mounted) return;
    AppBanner.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = ShellOverlayPanel.contentBottomInset(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: !AuthService.isLoggedIn
          ? _SignedOut(bottom: bottom)
          : _error != null && _items.isEmpty
          ? _Message(bottom: bottom, text: _error!)
          : _items.isEmpty && _catalog.listFetched
          ? _Message(
              bottom: bottom,
              text: _filter.hasActiveFilters
                  ? 'No rides match these filters'
                  : 'No rides yet. Upload a GPX or sync from Settings.',
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (_) => false,
              child: ListView.builder(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(0, 12, 0, bottom),
                itemCount: _items.length + 1 + (_loadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final count = selectedCount;
                    final title = count > 0
                        ? (count == 1 ? '1 selected' : '$count selected')
                        : (_total == 1 ? '1 ride' : '$_total rides');
                    final syncLine = RideSyncWatcher.instance.chromeMessage;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.86),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (syncLine != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    syncLine,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.62),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_items.isNotEmpty)
                            GestureDetector(
                              onTap: _selection.hasSelection
                                  ? _clearSelection
                                  : _selecting
                                  ? _selectAllMatching
                                  : _startSelecting,
                              child: Text(
                                _selection.hasSelection
                                    ? 'Clear'
                                    : _selecting
                                    ? 'Select all'
                                    : 'Select',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  final rideIndex = index - 1;
                  if (rideIndex >= _items.length) {
                    return const SizedBox(height: 24);
                  }
                  final item = _items[rideIndex];
                  final previous = rideIndex > 0 ? _items[rideIndex - 1] : null;
                  final tile = RideListTile(
                    item: item,
                    selected: _selection.isSelected(item.ride.id),
                    onToggleSelect: _selecting
                        ? () => _toggleSelect(item.ride.id)
                        : null,
                    onView: () => widget.onViewRide(item),
                    onStoryTap: item.ride.hasCollection
                        ? () => StoryDetailRequest.show(item.ride.storyId!)
                        : null,
                  );
                  if (!RideMonthSection.startsGroup(
                    item.ride.startedAt,
                    previous?.ride.startedAt,
                  )) {
                    return tile;
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RideMonthDivider(
                        startedAt: item.ride.startedAt,
                        first: rideIndex == 0,
                      ),
                      tile,
                    ],
                  );
                },
              ),
            ),
    );
  }
}

/// Groups rides by local calendar month for list headers.
@visibleForTesting
class RideMonthSection {
  RideMonthSection._();

  static String? key(DateTime? startedAt) {
    if (startedAt == null) return null;
    final local = startedAt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}';
  }

  static String label(DateTime? startedAt) {
    if (startedAt == null) return 'Undated';
    return DateFormat('MMMM y').format(startedAt.toLocal());
  }

  static bool startsGroup(DateTime? current, DateTime? previous) {
    if (previous == null) return true;
    return key(current) != key(previous);
  }
}

@visibleForTesting
class RideMonthDivider extends StatelessWidget {
  const RideMonthDivider({
    super.key,
    required this.startedAt,
    this.first = false,
  });

  final DateTime? startedAt;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, first ? 2 : 10, 20, 2),
      child: Row(
        children: [
          Text(
            RideMonthSection.label(startedAt),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.15,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ColoredBox(
              color: Colors.white.withValues(alpha: 0.14),
              child: const SizedBox(height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut({required this.bottom});

  final double bottom;

  @override
  Widget build(BuildContext context) {
    return _Message(
      bottom: bottom,
      text: 'Sign in from your profile to see your rides.',
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.bottom, required this.text});

  final double bottom;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(24, 48, 24, bottom),
      children: [
        DecoratedBox(
          decoration: MapChromeDecorations.parchmentPanel(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MapChromeTheme.brownText,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
