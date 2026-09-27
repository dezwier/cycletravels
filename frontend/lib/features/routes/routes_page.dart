import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/catalog_screen_header.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../stories/stories_page.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../rides/ride_list_tile.dart';
import '../rides/ride_selection.dart';
import '../rides/rides_page.dart';
import '../stories/story_catalog_store.dart';
import '../stories/story_detail_page.dart';
import '../stories/story_picker_sheet.dart';

class RoutesPage extends StatefulWidget {
  const RoutesPage({
    super.key,
    this.onStartBuilder,
    this.onClose,
    this.onSelectionCountChanged,
  });

  final VoidCallback? onStartBuilder;
  final VoidCallback? onClose;
  final ValueChanged<int>? onSelectionCountChanged;

  @override
  State<RoutesPage> createState() => RoutesPageState();
}

class RoutesPageState extends State<RoutesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingRoutes = true;
  List<ActivityListItem> _routes = [];
  String? _errorMessage;
  int _routeCount = 0;
  double _routeDistanceM = 0;
  int _routeDurationS = 0;
  bool _routeTotalsKnown = false;
  final RideSelection _selection = RideSelection();
  bool _selecting = false;
  int _tab = 0;
  final GlobalKey<StoriesPageState> _plannedKey = GlobalKey<StoriesPageState>();
  final StoryCatalogStore _planned = StoryCatalogStore.planned;

  int get selectedCount => _selection.selectedCount(_routes.length);

  @override
  void initState() {
    super.initState();
    AuthService.loginListenable.addListener(_onAuthChanged);
    _planned.addListener(_onPlanned);
    unawaited(_restoreRouteTotals());
    _loadRoutes();
  }

  static String _routeTotalsKey(String userId) => 'users/$userId/routes/totals';

  Future<void> _restoreRouteTotals() async {
    final userId = AuthService.userId;
    if (userId == null || userId.isEmpty) return;
    final json = await AppCache.instance.read(_routeTotalsKey(userId));
    if (!mounted || json == null) return;
    setState(() {
      if (_routeTotalsKnown) return;
      _routeCount = (json['count'] as num?)?.toInt() ?? 0;
      _routeDistanceM = (json['distance_m'] as num?)?.toDouble() ?? 0;
      _routeDurationS = (json['duration_s'] as num?)?.toInt() ?? 0;
      _routeTotalsKnown = true;
    });
  }

  void _rememberRouteTotals(List<ActivityListItem> items) {
    var distance = 0.0;
    var duration = 0;
    for (final item in items) {
      distance += item.ride.distanceM ?? 0;
      duration += item.ride.durationS ?? 0;
    }
    _routeCount = items.length;
    _routeDistanceM = distance;
    _routeDurationS = duration;
    _routeTotalsKnown = true;
    final userId = AuthService.userId;
    if (userId == null || userId.isEmpty) return;
    unawaited(
      AppCache.instance.write(_routeTotalsKey(userId), {
        'count': items.length,
        'distance_m': distance,
        'duration_s': duration,
      }),
    );
  }

  @override
  void dispose() {
    AuthService.loginListenable.removeListener(_onAuthChanged);
    _planned.removeListener(_onPlanned);
    super.dispose();
  }

  void _onPlanned() {
    if (mounted) setState(() {});
  }

  void _onAuthChanged() => _loadRoutes();

  void _notifySelection() {
    widget.onSelectionCountChanged?.call(selectedCount);
    if (mounted) setState(() {});
  }

  void _toggleSelect(String id) {
    _selection.toggle(id);
    if (_selection.selectAllMatchingFilter &&
        _selection.selectedCount(_routes.length) <= 0) {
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

  Future<void> addToPlannedTravel() async {
    if (selectedCount <= 0) return;
    final assigned = await StoryPickerSheet.show(
      context,
      kind: StoryKind.planned,
    );
    if (assigned == null || !mounted) return;
    try {
      final payload = _selection.toAssignPayload(filters: const {});
      if (payload['activity_ids'] is List) {
        payload['route_ids'] = payload.remove('activity_ids');
      }
      final result = await _apiService.assignRoutes(
        storyId: assigned,
        payload: payload,
      );
      final count = (result['assigned'] as num?)?.toInt() ?? selectedCount;
      _selection.clear();
      _selecting = false;
      _notifySelection();
      StoryCatalogRefresh.notify(storyId: assigned, dropMap: true);
      _toast(
        'Added $count ${count == 1 ? 'route' : 'routes'} to planned travel',
      );
      await _loadRoutes();
    } catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> _loadRoutes() async {
    if (!AuthService.isLoggedIn) {
      setState(() {
        _routes = [];
        _routeCount = 0;
        _routeDistanceM = 0;
        _routeDurationS = 0;
        _routeTotalsKnown = false;
        _isLoadingRoutes = false;
        _errorMessage = null;
      });
      return;
    }
    setState(() {
      _isLoadingRoutes = true;
      _errorMessage = null;
    });
    try {
      final routes = await _apiService.getAllRoutes();
      final items = [
        for (final json in routes) ActivityListItem.fromJson(json),
      ];
      items.sort((a, b) => -ActivityListItem.compareOldestFirst(a, b));
      setState(() {
        _routes = items;
        _rememberRouteTotals(items);
        _isLoadingRoutes = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoadingRoutes = false;
      });
    }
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
      final result = await _apiService.uploadRouteGpx(File(path));
      final imported = result['imported'] ?? 0;
      final failed = result['failed'] ?? 0;
      _toast(
        failed == 0
            ? 'Imported $imported ${imported == 1 ? 'route' : 'routes'}'
            : 'Imported $imported · $failed failed',
      );
      await _loadRoutes();
    } catch (e) {
      _toast(e.toString());
    }
  }

  void create() {
    if (!mounted) return;
    if (!AuthService.isLoggedIn) {
      AppBanner.show(context, 'Please log in to create a route');
      return;
    }
    widget.onStartBuilder?.call();
  }

  Future<void> reload() => _loadRoutes();

  void _toast(String message) {
    if (!mounted) return;
    AppBanner.show(context, message);
  }

  List<Map<String, dynamic>> get _plannedStories => [
    for (final story in _planned.stories)
      if ('${story['kind'] ?? StoryKind.travel}' == StoryKind.planned) story,
  ];

  bool get _subtitleLoading {
    if (_tab == 1) {
      return !_planned.listFetched && _plannedStories.isEmpty;
    }
    return !_routeTotalsKnown && AuthService.isLoggedIn;
  }

  String get _subtitle {
    if (_tab == 1) {
      var distance = 0.0;
      for (final story in _plannedStories) {
        final meters = story['distance_m'];
        if (meters is num) distance += meters.toDouble();
      }
      return catalogSummary(
        count: _plannedStories.length,
        distanceM: distance,
        singular: 'planned travel',
      );
    }
    return catalogSummary(
      count: _routeCount,
      distanceM: _routeDistanceM,
      singular: 'route',
      durationS: _routeDurationS,
    );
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
          tooltip: 'New planned travel',
          onPressed: () => _plannedKey.currentState?.create(),
        ),
        close,
      ];
    }
    final uploadAction = CatalogHeaderAction(
      icon: Icons.upload_rounded,
      tooltip: 'Upload',
      onPressed: () => unawaited(upload()),
    );
    if (selectedCount > 0) {
      return [
        uploadAction,
        CatalogHeaderAction(
          icon: Icons.auto_stories_rounded,
          tooltip: 'Add to planned travel',
          onPressed: () => unawaited(addToPlannedTravel()),
        ),
        close,
      ];
    }
    return [
      uploadAction,
      CatalogHeaderAction(
        icon: Icons.add_rounded,
        tooltip: 'New route',
        onPressed: create,
      ),
      close,
    ];
  }

  Widget? _selectControl() {
    if (_tab != 0 || !AuthService.isLoggedIn || _routes.isEmpty) return null;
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

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CatalogScreenHeader(
          title: 'Routes',
          actions: _headerActions(),
          subtitle: _subtitle,
          subtitleLoading: _subtitleLoading,
          tabs: const ['Routes', 'Planned Travels'],
          selectedTab: _tab,
          onTabChanged: (index) {
            if (_tab == index) return;
            setState(() => _tab = index);
          },
          trailing: _selectControl(),
        ),
        Expanded(
          child: _tab == 0 ? _routesBody(bottom) : _plannedBody(bottom),
        ),
      ],
    );
  }

  Widget _plannedBody(double bottom) {
    return StoriesPage(
      key: _plannedKey,
      kind: StoryKind.planned,
      bottomInset: bottom,
      topInset: 4,
      compactEmpty: true,
    );
  }

  Widget _routesBody(double bottom) {
    if (!AuthService.isLoggedIn) {
      return _Message(bottom: bottom, text: 'Log in to see your routes.');
    }
    if (_errorMessage != null && _routes.isEmpty) {
      return _Message(bottom: bottom, text: _errorMessage!);
    }
    if (_routes.isEmpty && !_isLoadingRoutes) {
      return _Message(
        bottom: bottom,
        text: 'No routes yet. Tap New to draw one on the map.',
      );
    }
    final months = RideMonthSection.totals(_routes);
    return RefreshIndicator(
      onRefresh: _loadRoutes,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 4, 0, bottom),
        itemCount: _routes.length,
        itemBuilder: (context, routeIndex) {
          final item = _routes[routeIndex];
          final previous = routeIndex > 0 ? _routes[routeIndex - 1] : null;
          final tile = RideListTile(
            item: item,
            selected: _selection.isSelected(item.ride.id),
            onToggleSelect: _selecting
                ? () => _toggleSelect(item.ride.id)
                : null,
            onView: () => TrackDetailRequest.show(item, isRoute: true),
            onStoryTap: item.ride.hasCollection
                ? () => StoryDetailRequest.show(
                    item.ride.storyId!,
                    kind: StoryKind.planned,
                  )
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
                first: routeIndex == 0,
                trailing: bucket == null
                    ? null
                    : catalogSummary(
                        count: bucket.count,
                        distanceM: bucket.distanceM,
                        singular: 'route',
                      ),
              ),
              tile,
            ],
          );
        },
      ),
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
