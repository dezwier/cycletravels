import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/catalog_screen_header.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../stories/stories_page.dart';
import '../stories/story_catalog_store.dart';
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
    this.onClose,
    this.onSelectionCountChanged,
  });

  final void Function(ActivityListItem item) onViewRide;
  final VoidCallback? onClose;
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
  int _tab = 0;
  double _distanceM = 0;
  int _durationS = 0;
  bool _totalsKnown = false;
  final GlobalKey<StoriesPageState> _storiesKey = GlobalKey<StoriesPageState>();
  final StoryCatalogStore _travels = StoryCatalogStore.instance;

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
    _travels.addListener(_onTravels);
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
    _travels.removeListener(_onTravels);
    super.dispose();
  }

  void _onTravels() {
    if (mounted) setState(() {});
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
        _distanceM = 0;
        _durationS = 0;
        _totalsKnown = false;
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
      _distanceM = _catalog.list.distanceM;
      _durationS = _catalog.list.durationS;
      _totalsKnown = _catalog.list.totalsKnown;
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
        if (page.containsKey('distance_m')) {
          _distanceM = (page['distance_m'] as num?)?.toDouble() ?? 0;
          _durationS = (page['duration_s'] as num?)?.toInt() ?? 0;
          _totalsKnown = true;
        }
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

  List<Map<String, dynamic>> get _travelStories => [
    for (final story in _travels.stories)
      if ('${story['kind'] ?? StoryKind.travel}' == StoryKind.travel) story,
  ];

  bool get _subtitleLoading {
    if (_tab == 1) {
      return !_travels.listFetched && _travelStories.isEmpty;
    }
    return !_catalog.listFetched && _items.isEmpty && AuthService.isLoggedIn;
  }

  String get _subtitle {
    if (_tab == 1) {
      var distance = 0.0;
      for (final story in _travelStories) {
        final meters = story['distance_m'];
        if (meters is num) distance += meters.toDouble();
      }
      return catalogSummary(
        count: _travelStories.length,
        distanceM: distance,
        singular: 'travel',
      );
    }
    final syncLine = RideSyncWatcher.instance.chromeMessage;
    final distance = _totalsKnown
        ? _distanceM
        : _items.fold<double>(
            0,
            (sum, item) => sum + (item.ride.distanceM ?? 0),
          );
    final duration = _totalsKnown
        ? _durationS
        : _items.fold<int>(0, (sum, item) => sum + (item.ride.durationS ?? 0));
    final line = catalogSummary(
      count: _total,
      distanceM: distance,
      singular: 'ride',
      durationS: duration,
    );
    if (syncLine == null) return line;
    return '$line\n$syncLine';
  }

  List<CatalogHeaderAction> _headerActions() {
    final close = CatalogHeaderAction(
      icon: Icons.close_rounded,
      tooltip: 'Close',
      onPressed: widget.onClose ?? () {},
    );
    if (_tab == 1) {
      return [
        CatalogHeaderAction(
          icon: Icons.add_rounded,
          tooltip: 'New travel',
          onPressed: () => _storiesKey.currentState?.create(),
        ),
        close,
      ];
    }
    final filter = CatalogHeaderAction(
      icon: Icons.filter_alt_rounded,
      tooltip: 'Filter',
      color: _filter.hasActiveFilters ? AppTheme.darkGreen : null,
      onPressed: openFilter,
    );
    if (selectedCount > 0) {
      return [
        CatalogHeaderAction(
          icon: Icons.auto_stories_rounded,
          tooltip: 'Add to travel',
          onPressed: () => unawaited(addToStory()),
        ),
        filter,
        close,
      ];
    }
    return [
      CatalogHeaderAction(
        icon: Icons.upload_rounded,
        tooltip: 'Upload',
        onPressed: () => unawaited(upload()),
      ),
      CatalogHeaderAction(
        icon: Icons.sync_rounded,
        tooltip: 'Sync',
        onPressed: () => unawaited(sync()),
      ),
      filter,
      close,
    ];
  }

  Widget? _selectControl() {
    if (_tab != 0 || !AuthService.isLoggedIn || _items.isEmpty) return null;
    final label = _selection.hasSelection
        ? 'Clear'
        : _selecting
        ? 'Select all'
        : 'Select';
    return GestureDetector(
      onTap: _selection.hasSelection
          ? _clearSelection
          : _selecting
          ? _selectAllMatching
          : _startSelecting,
      child: Text(
        label,
        style: TextStyle(
          color: DetailScreenPalette.textSecondaryColor(context),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    AppBanner.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CatalogScreenHeader(
          title: 'Rides',
          actions: _headerActions(),
          subtitle: _subtitle,
          subtitleLoading: _subtitleLoading,
          tabs: const ['Rides', 'Travels'],
          selectedTab: _tab,
          onTabChanged: (index) {
            if (_tab == index) return;
            setState(() => _tab = index);
          },
          trailing: _selectControl(),
        ),
        Expanded(child: _tab == 0 ? _ridesBody(bottom) : _travelsBody(bottom)),
      ],
    );
  }

  Widget _travelsBody(double bottom) {
    return StoriesPage(
      key: _storiesKey,
      kind: StoryKind.travel,
      bottomInset: bottom,
      topInset: 4,
      compactEmpty: true,
    );
  }

  Widget _ridesBody(double bottom) {
    if (!AuthService.isLoggedIn) return _SignedOut(bottom: bottom);
    if (_error != null && _items.isEmpty) {
      return _Message(bottom: bottom, text: _error!);
    }
    if (_items.isEmpty && _catalog.listFetched) {
      return _Message(
        bottom: bottom,
        text: _filter.hasActiveFilters
            ? 'No rides match these filters'
            : 'No rides yet. Upload a GPX or sync from Settings.',
      );
    }
    final months = RideMonthSection.totals(_items);
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(0, 4, 0, bottom),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, rideIndex) {
        if (rideIndex >= _items.length) {
          return const SizedBox(height: 24);
        }
        final item = _items[rideIndex];
        final previous = rideIndex > 0 ? _items[rideIndex - 1] : null;
        final tile = RideListTile(
          item: item,
          selected: _selection.isSelected(item.ride.id),
          onToggleSelect: _selecting ? () => _toggleSelect(item.ride.id) : null,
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
        final bucket = months[RideMonthSection.key(item.ride.startedAt)];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RideMonthDivider(
              startedAt: item.ride.startedAt,
              first: rideIndex == 0,
              trailing: bucket == null
                  ? null
                  : catalogSummary(
                      count: bucket.count,
                      distanceM: bucket.distanceM,
                      singular: 'ride',
                    ),
            ),
            tile,
          ],
        );
      },
    );
  }
}

/// Groups list rows by local calendar month.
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

  static Map<String?, ({int count, double distanceM})> totals(
    List<ActivityListItem> items,
  ) {
    final out = <String?, ({int count, double distanceM})>{};
    for (final item in items) {
      final month = key(item.ride.startedAt);
      final current = out[month];
      final distance = item.ride.distanceM ?? 0;
      out[month] = (
        count: (current?.count ?? 0) + 1,
        distanceM: (current?.distanceM ?? 0) + distance,
      );
    }
    return out;
  }
}

class RideMonthDivider extends StatelessWidget {
  const RideMonthDivider({
    super.key,
    required this.startedAt,
    this.trailing,
    this.first = false,
  });

  final DateTime? startedAt;
  final String? trailing;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, first ? 6 : 16, 20, 6),
      child: Row(
        children: [
          Text(
            RideMonthSection.label(startedAt),
            style: TextStyle(
              color: DetailScreenPalette.textColor(context),
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              trailing ?? '',
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: DetailScreenPalette.textSecondaryColor(context),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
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
