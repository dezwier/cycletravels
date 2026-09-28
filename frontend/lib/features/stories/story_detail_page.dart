import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/detail_hero_header.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/map_detail_sheet.dart';
import '../map/detail_map_view.dart';
import '../map/ride_line_style.dart';
import '../profiles/ride_stats.dart';
import '../rides/ride_list_tile.dart';
import '../rides/ride_stat_metric_card.dart';
import '../routes/elevation_profile_chart.dart';
import '../routes/route_along.dart';
import '../routes/surface_mix_chart.dart';
import '../routes/track_combine.dart';
import '../routes/track_detail_store.dart';
import 'story_catalog_store.dart';
import 'story_edit_form.dart';
import 'story_hero_layout.dart';

Map<String, dynamic> mergeStoryPayload(
  Map<String, dynamic>? current,
  Map<String, dynamic> incoming,
) {
  if (current == null) return Map<String, dynamic>.from(incoming);
  const keepIfIncomingNull = [
    'distance_m',
    'first_activity_at',
    'last_activity_at',
  ];
  return {
    ...current,
    ...incoming,
    for (final key in keepIfIncomingNull)
      if (incoming[key] == null && current[key] != null) key: current[key],
  };
}

/// Opens the full-screen travel detail overlay.
class StoryDetailRequest {
  static final ValueNotifier<int> tick = ValueNotifier(0);
  static String? storyId;
  static String kind = StoryKind.travel;
  static Map<String, dynamic>? initialStoryData;
  static VoidCallback? onDeleted;

  static void show(
    String storyId, {
    String kind = StoryKind.travel,
    Map<String, dynamic>? initialStoryData,
    VoidCallback? onDeleted,
  }) {
    StoryDetailRequest.storyId = storyId;
    StoryDetailRequest.kind = kind;
    StoryDetailRequest.initialStoryData = initialStoryData;
    StoryDetailRequest.onDeleted = onDeleted;
    tick.value++;
  }
}

class StoryDetailPage extends StatefulWidget {
  final String storyId;
  final Map<String, dynamic>? initialStoryData;
  final VoidCallback? onDeleted; // Callback when story is deleted

  const StoryDetailPage({
    super.key,
    required this.storyId,
    this.kind = StoryKind.travel,
    this.initialStoryData,
    this.onDeleted,
    this.onClose,
    this.onRecenter,
    this.onMapChanged,
    this.trackLoader,
    this.activitiesLoader,
    this.shown = true,
  });

  final String kind;
  final VoidCallback? onClose;
  final VoidCallback? onRecenter;
  final ValueChanged<DetailMapView>? onMapChanged;

  /// When false the travel stays mounted but does not draw on the map.
  final bool shown;

  final Future<TrackDetail> Function({
    required String id,
    required bool isRoute,
  })?
  trackLoader;

  /// Pages of rides beyond the catalog snapshot. Tests supply this.
  final Future<Map<String, dynamic>> Function({
    required String storyId,
    int limit,
    String? cursor,
  })?
  activitiesLoader;

  @override
  State<StoryDetailPage> createState() => _StoryDetailPageState();
}

class _StoryDetailPageState extends State<StoryDetailPage> {
  static const _previewRideCount = 5;

  final ApiService _apiService = ApiService();
  late final StoryCatalogStore _catalog = StoryCatalogStore.forKind(
    widget.kind,
  );

  bool get _membersAreRoutes => widget.kind == StoryKind.planned;
  bool _isDeleting = false;
  Map<String, dynamic>? _story;
  String? _errorMessage;
  RidePeriodStats _stats = RidePeriodStats.empty;
  bool _statsReady = false;
  final List<ActivityListItem> _rides = [];
  String? _ridesCursor;
  int _ridesTotal = 0;
  bool _ridesExpanded = false;
  bool _ridesLoading = false;
  bool _loadingAllRides = false;
  bool _mapInteracting = false;
  final _sheetHeight = ValueNotifier<double>(0);
  final _sheet = MapDetailSheetController();
  List<ElevationSample> _elevation = const [];
  List<SurfaceShare> _surfaceMix = const [];
  CombinedRouteAlong _combined = CombinedRouteAlong.fromTracks(const []);
  String? _focusedRideId;
  Map<String, List<ElevationSample>> _rideWindows = const {};
  Map<String, List<List<double>>> _trackLines = const {};
  final ValueNotifier<RouteCursor?> _cursor = ValueNotifier(null);
  bool _trackLoading = false;
  String? _trackIdsKey;
  int _trackRequest = 0;

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_onCatalog);
    _cursor.addListener(_publishMap);
    _seedFromCatalog();
    unawaited(_catalog.ensureStory(widget.storyId));
    unawaited(_loadTrackOverview());
    WidgetsBinding.instance.addPostFrameCallback((_) => _publishMap());
  }

  @override
  void didUpdateWidget(covariant StoryDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown && !oldWidget.shown) _publishMap();
  }

  @override
  void dispose() {
    _catalog.removeListener(_onCatalog);
    _cursor.removeListener(_publishMap);
    _sheetHeight.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _seedFromCatalog() {
    final cached = widget.initialStoryData ?? _catalog.story(widget.storyId);
    if (cached != null) {
      _story = mergeStoryPayload(_story, cached);
    }
    final stats = _catalog.stats(widget.storyId);
    if (stats != null) {
      _stats = RidePeriodStats.fromJson(stats);
      _statsReady = true;
    }
    final rides = _catalog.rides(widget.storyId);
    if (!_ridesExpanded &&
        rides.items.isNotEmpty &&
        _rides.length <= rides.items.length) {
      _rides
        ..clear()
        ..addAll(rides.items);
      _rides.sort(ActivityListItem.compareOldestFirst);
      _ridesCursor = _cursorOrNull(rides.nextCursor);
      _ridesTotal = rides.total;
    }
  }

  void _onCatalog() {
    if (!mounted) return;
    setState(_seedFromCatalog);
    _publishMap();
    unawaited(_loadTrackOverview());
    unawaited(_loadAllRides());
  }

  Future<void> _loadStory() => _catalog.ensureStory(widget.storyId);

  void _applyStatsFromRides() {
    if (_rides.isEmpty) return;
    setState(() {
      _statsReady = true;
      _stats = RidePeriodStats.fromRides(
        _rides.map(
          (item) => (
            startedAt: item.ride.startedAt,
            distanceM: item.ride.distanceM,
            durationS: item.ride.durationS,
            elevationM: item.ride.elevationM,
          ),
        ),
      );
    });
  }

  String? _cursorOrNull(String? cursor) {
    if (cursor == null || cursor.isEmpty) return null;
    return cursor;
  }

  Future<Map<String, dynamic>> _fetchActivityPage({String? cursor}) {
    final loader = widget.activitiesLoader;
    if (loader != null) {
      return loader(storyId: widget.storyId, limit: 100, cursor: cursor);
    }
    return _apiService.listStoryActivities(
      storyId: widget.storyId,
      limit: 100,
      cursor: cursor,
    );
  }

  Future<void> _loadRides({
    bool reset = true,
    bool refreshTracks = true,
  }) async {
    if (_ridesLoading) return;
    setState(() => _ridesLoading = true);
    try {
      final page = await _fetchActivityPage(
        cursor: reset ? null : _ridesCursor,
      );
      if (!mounted) return;
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ActivityListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      setState(() {
        if (reset) {
          _rides
            ..clear()
            ..addAll(items);
        } else {
          _rides.addAll(items);
        }
        _rides.sort(ActivityListItem.compareOldestFirst);
        _ridesCursor = _cursorOrNull(page['next_cursor'] as String?);
        _ridesTotal = (page['total'] as num?)?.toInt() ?? _rides.length;
        _ridesLoading = false;
      });
      if (_stats.trips == 0) _applyStatsFromRides();
      _publishMap();
      if (refreshTracks) unawaited(_loadTrackOverview());
    } catch (_) {
      if (mounted) setState(() => _ridesLoading = false);
    }
  }

  /// Elevation and map framing use every ride, including ones still hidden
  /// behind the short card preview.
  Future<void> _loadAllRides() async {
    if (_loadingAllRides || _ridesCursor == null) return;
    _loadingAllRides = true;
    var grew = false;
    try {
      while (mounted && _ridesCursor != null) {
        final before = _ridesCursor;
        final count = _rides.length;
        await _loadRides(reset: false, refreshTracks: false);
        if (!mounted || _ridesCursor == before) break;
        if (_rides.length > count) grew = true;
      }
    } finally {
      _loadingAllRides = false;
    }
    if (grew && mounted) {
      _publishMap();
      unawaited(_loadTrackOverview());
    }
  }

  Future<void> _showMoreRides() async {
    setState(() => _ridesExpanded = true);
    await _loadAllRides();
  }

  Future<void> _loadTrackOverview() async {
    final ids = [for (final item in _rides) item.ride.id];
    final key = ids.join(',');
    if (key == _trackIdsKey) return;
    final request = ++_trackRequest;
    _trackIdsKey = key;
    if (ids.isEmpty) {
      if (!mounted) return;
      setState(() {
        _elevation = const [];
        _surfaceMix = const [];
        _trackLoading = false;
      });
      return;
    }
    setState(() => _trackLoading = true);
    final custom = widget.trackLoader;
    if (custom != null) {
      final details = await Future.wait(
        ids.map((id) async {
          try {
            return await custom(id: id, isRoute: _membersAreRoutes);
          } catch (_) {
            return null;
          }
        }),
      );
      if (!mounted || request != _trackRequest) return;
      _applyTrackOverview(details);
      return;
    }
    final store = TrackDetailStore.instance;
    await Future.wait([
      for (final id in ids) store.hydrate(id, isRoute: _membersAreRoutes),
    ]);
    if (!mounted || request != _trackRequest) return;
    _applyTrackOverview([
      for (final id in ids) store.get(id, isRoute: _membersAreRoutes),
    ]);
    await Future.wait([
      for (final id in ids)
        () async {
          try {
            await store.refresh(id, isRoute: _membersAreRoutes);
          } catch (_) {}
        }(),
    ]);
    if (!mounted || request != _trackRequest) return;
    _applyTrackOverview([
      for (final id in ids) store.get(id, isRoute: _membersAreRoutes),
    ]);
  }

  void _applyTrackOverview(List<TrackDetail?> details) {
    final loaded = [
      for (final detail in details)
        if (detail != null) detail,
    ];
    final byId = <String, TrackDetail>{
      for (final detail in loaded) detail.id: detail,
    };
    final built = buildTravelElevation([
      for (final item in _rides)
        (
          id: item.ride.id,
          distanceM: item.ride.distanceM ?? byId[item.ride.id]?.distanceM,
          profile:
              byId[item.ride.id]?.elevationProfile ?? const <ElevationSample>[],
        ),
    ]);
    final fitted = fitTravelElevationToTotal(
      built.series,
      built.windows,
      _statsReady ? _stats.km * 1000 : null,
    );
    setState(() {
      _elevation = fitted.series;
      _rideWindows = fitted.windows;
      _surfaceMix = combineSurfaceMixes([
        for (final detail in loaded) detail.surfaceMix,
      ]);
      _combined = CombinedRouteAlong.fromTracks(loaded);
      _trackLines = {
        for (final detail in loaded)
          if (detail.coordinates.length >= 2) detail.id: detail.coordinates,
      };
      _trackLoading = false;
    });
    _cursor.value = null;
    _publishMap();
  }

  List<ElevationSample> get _chartElevation {
    final rideId = _focusedRideId;
    final window = rideId == null ? null : _rideWindows[rideId];
    if (window == null || window.length < 2) return _elevation;
    return window;
  }

  void _recenter() {
    setState(() => _focusedRideId = null);
    _publishMap();
    widget.onRecenter?.call();
  }

  void _onSheetHeight(double height) {
    if ((_sheetHeight.value - height).abs() >= 1) {
      _sheetHeight.value = height;
    }
    _publishMap();
  }

  void _publishMap() {
    final onMapChanged = widget.onMapChanged;
    if (!widget.shown || onMapChanged == null || !mounted) return;
    final lines = <List<List<double>>>[];
    List<List<double>>? fitLine;
    final covered = <String>{};
    void addLine(String? id, List<List<double>> line) {
      if (line.length < 2) return;
      if (id != null && covered.contains(id)) return;
      lines.add(line);
      if (id != null && id == _focusedRideId) fitLine = line;
    }

    for (final entry in _trackLines.entries) {
      addLine(entry.key, entry.value);
      covered.add(entry.key);
    }
    final geo = _linesFromGeo(_catalog.mapGeoJson(widget.storyId));
    for (final entry in geo) {
      addLine(entry.id, entry.line);
    }
    for (final entry in geo) {
      final id = entry.id;
      if (id != null) covered.add(id);
    }
    for (final item in _rides) {
      addLine(item.ride.id, item.preview);
    }
    if (lines.isEmpty) return;
    onMapChanged(
      DetailMapView(
        lines: lines,
        routeColor: _story?['route_color'] as String?,
        cursor: _cursor.value,
        sheetHeight: _sheetHeight.value,
        fitLine: fitLine,
        fitBounds: _focusedRideId == null ? _travelBounds() : null,
      ),
    );
  }

  /// Union of every ride's stored extent, then its line if the extent is missing.
  DetailMapBounds? _travelBounds() {
    double? west;
    double? east;
    double? south;
    double? north;
    void grow(double lng, double lat) {
      west = west == null || lng < west! ? lng : west;
      east = east == null || lng > east! ? lng : east;
      south = south == null || lat < south! ? lat : south;
      north = north == null || lat > north! ? lat : north;
    }

    void growLine(List<List<double>> line) {
      for (final point in line) {
        if (point.length < 2) continue;
        grow(point[0], point[1]);
      }
    }

    for (final item in _rides) {
      if (item.hasBounds) {
        grow(item.minLng!, item.minLat!);
        grow(item.maxLng!, item.maxLat!);
        continue;
      }
      final line = _trackLines[item.ride.id];
      if (line != null) {
        growLine(line);
      } else {
        growLine(item.preview);
      }
    }
    for (final line in _trackLines.values) {
      growLine(line);
    }
    for (final entry in _linesFromGeo(_catalog.mapGeoJson(widget.storyId))) {
      growLine(entry.line);
    }
    final minLng = west;
    final maxLng = east;
    final minLat = south;
    final maxLat = north;
    if (minLng == null || maxLng == null || minLat == null || maxLat == null) {
      return null;
    }
    if ((maxLng - minLng).abs() < 1e-7 && (maxLat - minLat).abs() < 1e-7) {
      return null;
    }
    return DetailMapBounds(
      minLng: minLng,
      minLat: minLat,
      maxLng: maxLng,
      maxLat: maxLat,
    );
  }

  List<({String? id, List<List<double>> line})> _linesFromGeo(
    Map<String, dynamic>? geo,
  ) {
    final features = geo?['features'];
    if (features is! List) return const [];
    final lines = <({String? id, List<List<double>> line})>[];
    for (final feature in features) {
      if (feature is! Map) continue;
      final id =
          feature['id']?.toString() ??
          (feature['properties'] is Map
              ? (feature['properties'] as Map)['id']?.toString()
              : null);
      final geometry = feature['geometry'];
      if (geometry is String) {
        try {
          final decoded = jsonDecode(geometry);
          if (decoded is Map) {
            lines.addAll(_linesFromGeometry(decoded, id));
          }
        } catch (_) {}
        continue;
      }
      if (geometry is! Map) continue;
      lines.addAll(_linesFromGeometry(geometry, id));
    }
    return lines;
  }

  List<({String? id, List<List<double>> line})> _linesFromGeometry(
    Map<dynamic, dynamic> geometry,
    String? id,
  ) {
    final type = geometry['type'];
    final coords = geometry['coordinates'];
    if (type == 'LineString') {
      return [(id: id, line: _lngLatPairs(coords))];
    }
    if (type == 'MultiLineString' && coords is List) {
      return [for (final part in coords) (id: id, line: _lngLatPairs(part))];
    }
    final walked = _lngLatPairs(coords);
    if (walked.length >= 2) return [(id: id, line: walked)];
    return const [];
  }

  List<List<double>> _lngLatPairs(Object? coords) {
    if (coords is! List) return const [];
    final points = <List<double>>[];
    for (final point in coords) {
      if (point is! List || point.length < 2) continue;
      final lng = point[0];
      final lat = point[1];
      if (lng is! num || lat is! num) continue;
      points.add([lng.toDouble(), lat.toDouble()]);
    }
    return points;
  }

  void _setCursorFromElevation(double distanceM) {
    final next = _combined.pointAt(distanceM);
    if (next != null) _cursor.value = next;
  }

  Future<void> _showEditStoryDialog() async {
    if (_story == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StoryEditForm(
        storyId: widget.storyId,
        story: _story!,
        onSaved: (updatedStory) {
          Navigator.of(context).pop();
          setState(() {
            _story = {..._story!, ...updatedStory};
          });
          _catalog.upsertStory(updatedStory);
          StoryCatalogRefresh.notify(storyId: widget.storyId, dropMap: true);
          AppBanner.show(context, 'Travel updated successfully!');
        },
        onError: (error) {
          AppBanner.show(context, 'Error updating travel: $error');
        },
      ),
    );
  }

  Future<void> _deleteStory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Travel'),
        content: const Text(
          'Are you sure you want to delete this travel? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _isDeleting = true;
    });

    try {
      await _apiService.deleteStory(widget.storyId);
      await _catalog.removeStory(widget.storyId);
      StoryCatalogRefresh.notify();
      if (mounted) {
        widget.onDeleted?.call();
        AppBanner.show(context, 'Travel deleted successfully');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        AppBanner.show(context, 'Error deleting travel: ${e.toString()}');
      }
    }
  }

  bool _isCurrentUserAuthor() {
    if (!AuthService.isLoggedIn || _story == null) return false;
    final author = _story!['author'] as Map<String, dynamic>?;
    if (author == null) return false;
    final authorId = author['id'] as String?;
    return authorId != null && authorId == AuthService.userId;
  }

  String get _headerTitle {
    final title = (_story?['title'] as String?)?.trim();
    if (title == null || title.isEmpty) {
      return _story == null ? '' : 'Untitled';
    }
    return title;
  }

  String get _bannerSubtitle {
    final fromStory = _dateRangeLabel(
      firstRaw: _story?['first_activity_at'],
      lastRaw: _story?['last_activity_at'],
    );
    if (fromStory.isNotEmpty) return fromStory;
    DateTime? first;
    DateTime? last;
    for (final item in _rides) {
      final at = item.ride.startedAt;
      if (at == null) continue;
      if (first == null || at.isBefore(first)) first = at;
      if (last == null || at.isAfter(last)) last = at;
    }
    return _dateRangeLabel(firstRaw: first, lastRaw: last);
  }

  String _dateRangeLabel({Object? firstRaw, Object? lastRaw}) {
    DateTime? parseDate(Object? raw) {
      if (raw is DateTime) return raw;
      if (raw is String && raw.trim().isNotEmpty) {
        return DateTime.tryParse(raw.trim());
      }
      return null;
    }

    final first = parseDate(firstRaw);
    final last = parseDate(lastRaw);
    if (first == null && last == null) return '';
    final a = first ?? last!;
    final b = last ?? first!;
    final start = a.isBefore(b) ? a : b;
    final end = a.isBefore(b) ? b : a;
    if (start.year == end.year && start.month == end.month) {
      return DateFormat('MMM y').format(start);
    }
    if (start.year == end.year) {
      return '${DateFormat('MMM').format(start)} - ${DateFormat('MMM y').format(end)}';
    }
    return '${DateFormat('MMM y').format(start)} - ${DateFormat('MMM y').format(end)}';
  }

  String? get _imageUrl {
    final imageUrl = _story?['image_url'];
    if (imageUrl == null) return null;
    final urlStr = imageUrl.toString().trim();
    return urlStr.isEmpty ? null : urlStr;
  }

  bool get _hasStoryText {
    final summary = (_story?['summary'] as String?)?.trim() ?? '';
    final text = (_story?['text'] as String?)?.trim() ?? '';
    return summary.isNotEmpty || text.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    if (_story != null) return _buildBody();
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: _errorMessage != null
          ? _buildError()
          : _catalog.storyFetched(widget.storyId)
          ? const Center(child: Text('Travel not found'))
          : const SizedBox.shrink(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            'Error loading travel',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadStory, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final cardColor = DetailScreenPalette.cardColor(context);
    final textColor = DetailScreenPalette.textColor(context);
    final textSecondaryColor = DetailScreenPalette.textSecondaryColor(context);
    final imageUrl = _imageUrl;
    final visibleRides = _ridesExpanded
        ? _rides
        : _rides.take(_previewRideCount).toList();
    final canShowMore =
        !_ridesExpanded &&
        (_rides.length > _previewRideCount || _ridesTotal > _previewRideCount);
    final bottom = MediaQuery.paddingOf(context).bottom + 24;

    return Stack(
      children: [
        MapDetailSheet(
          controller: _sheet,
          onHeightChanged: _onSheetHeight,
          builder: (context, scrollController) {
            return RefreshIndicator(
              onRefresh: () async {
                await _catalog.ensureStory(widget.storyId);
              },
              child: CustomScrollView(
                controller: scrollController,
                physics: _mapInteracting
                    ? const NeverScrollableScrollPhysics()
                    : const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (_errorMessage != null && _story != null)
                    SliverToBoxAdapter(child: _refreshWarning()),
                  SliverToBoxAdapter(
                    child: DetailHeroHeader(
                      imageUrl: imageUrl,
                      title: _headerTitle,
                      subtitle: _bannerSubtitle,
                      showOwnerActions: _isCurrentUserAuthor(),
                      isDeleting: _isDeleting,
                      onEdit: _showEditStoryDialog,
                      onDelete: _deleteStory,
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      StoryHeroLayout.cardEdgeInset,
                      16,
                      StoryHeroLayout.cardEdgeInset,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: RidePeriodStatsGrid(
                        period: _stats,
                        loading: !_statsReady,
                        cardColor: cardColor,
                        textColor: textColor,
                        textSecondaryColor: textSecondaryColor,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      StoryHeroLayout.cardEdgeInset,
                      0,
                      StoryHeroLayout.cardEdgeInset,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: DetailSectionCard(
                        title: 'Elevation profile',
                        child: ValueListenableBuilder<RouteCursor?>(
                          valueListenable: _cursor,
                          builder: (context, cursor, _) {
                            return ElevationProfileChart(
                              samples: _chartElevation,
                              loading: _trackLoading,
                              style: DetailChartStyle.theme(context),
                              framed: false,
                              showTitle: false,
                              lineColor: RideLineStyle.parse(
                                _story!['route_color'] as String?,
                              ),
                              cursorDistanceM: cursor?.distanceM,
                              onCursor: _setCursorFromElevation,
                              onInteracting: (active) {
                                if (_mapInteracting == active) return;
                                setState(() => _mapInteracting = active);
                              },
                              emptyLabel: _membersAreRoutes
                                  ? 'Elevation profile appears when routes have GPS data'
                                  : 'Elevation profile appears when rides have GPS data',
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      StoryHeroLayout.cardEdgeInset,
                      0,
                      StoryHeroLayout.cardEdgeInset,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: DetailSectionCard(
                        title: 'Surface',
                        child: SurfaceMixChart(
                          shares: _surfaceMix,
                          loading: _trackLoading,
                          style: DetailChartStyle.theme(context),
                          framed: false,
                          emptyLabel: _membersAreRoutes
                              ? 'Surface mix appears when routes have GPS data'
                              : 'Surface mix appears when rides have GPS data',
                        ),
                      ),
                    ),
                  ),
                  if (visibleRides.isNotEmpty)
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = visibleRides[index];
                        return RideListTile(
                          item: item,
                          index: index + 1,
                          showStory: false,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          cardColor: cardColor,
                          textColor: textColor,
                          textSecondaryColor: textSecondaryColor,
                          onView: () => TrackDetailRequest.show(
                            item,
                            isRoute: _membersAreRoutes,
                          ),
                        );
                      }, childCount: visibleRides.length),
                    ),
                  if (canShowMore)
                    SliverToBoxAdapter(
                      child: Center(
                        child: TextButton(
                          onPressed: _ridesLoading ? null : _showMoreRides,
                          child: Text(_ridesLoading ? 'Loading…' : 'Show more'),
                        ),
                      ),
                    ),
                  if (_hasStoryText)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
                      sliver: SliverToBoxAdapter(child: _buildText()),
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: bottom)),
                ],
              ),
            );
          },
        ),
        ValueListenableBuilder<double>(
          valueListenable: _sheetHeight,
          builder: (context, height, _) {
            return DetailMapChrome(
              sheetHeight: height,
              onClose: widget.onClose,
              onRecenter: _recenter,
            );
          },
        ),
      ],
    );
  }

  Widget _refreshWarning() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.orange.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange[700],
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(fontSize: 14, color: Colors.orange[700]),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              setState(() {
                _errorMessage = null;
              });
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            color: Colors.orange[700],
          ),
        ],
      ),
    );
  }

  Widget _buildText() {
    final summary = (_story!['summary'] as String?)?.trim() ?? '';
    final text = (_story!['text'] as String?)?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.darkGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppTheme.darkGreen.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Text(
              summary,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                height: 1.5,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (text.isNotEmpty)
          MarkdownBody(
            data: text,
            styleSheet: MarkdownStyleSheet(
              p: TextStyle(
                fontSize: 16,
                height: 1.7,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h1: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h1Padding: const EdgeInsets.only(top: 32, bottom: 0),
              h2: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h2Padding: const EdgeInsets.only(top: 12, bottom: 0),
              h3: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h3Padding: const EdgeInsets.only(top: 12, bottom: 0),
              strong: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              em: TextStyle(
                fontStyle: FontStyle.italic,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              code: TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[800]
                    : Colors.grey[200],
              ),
              codeblockDecoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[800]
                    : Colors.grey[200],
                borderRadius: BorderRadius.circular(4),
              ),
              blockquote: TextStyle(
                fontStyle: FontStyle.italic,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
              blockquoteDecoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: AppTheme.darkGreen, width: 4),
                ),
              ),
              listBullet: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
              ),
              listBulletPadding: const EdgeInsets.only(
                top: 9,
                bottom: 0,
                left: 0,
              ),
              horizontalRuleDecoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
