import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/detail_hero_header.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/map_detail_sheet.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../map/detail_map_view.dart';
import '../map/ride_line_style.dart';
import '../rides/ride_list_tile.dart';
import '../rides/ride_media.dart';
import '../rides/ride_media_picker_page.dart';
import '../rides/ride_media_stage.dart';
import '../rides/ride_media_store.dart';
import '../rides/ride_media_window.dart';
import '../stories/story_catalog_store.dart';
import '../stories/story_detail_page.dart';
import '../stories/story_picker_sheet.dart';
import '../rides/ride_stat_metric_card.dart';
import '../stories/story_hero_layout.dart';
import 'distance_series_chart.dart';
import 'elevation_profile_chart.dart';
import 'route_along.dart';
import 'route_builder_controller.dart';
import 'surface_mix_chart.dart';
import 'track_detail_store.dart';
import 'waypoint_insert.dart';
import 'waypoint_list.dart';

/// Full screen for one past ride or saved route.
class TrackDetailPage extends StatefulWidget {
  const TrackDetailPage({
    super.key,
    required this.item,
    required this.isRoute,
    required this.onEdit,
    this.onClose,
    this.onRecenter,
    this.onMapChanged,
    this.loader,
  });

  final ActivityListItem item;
  final bool isRoute;
  final ValueChanged<TrackBuilderSeed> onEdit;
  final VoidCallback? onClose;
  final VoidCallback? onRecenter;
  final ValueChanged<DetailMapView>? onMapChanged;
  final Future<TrackDetail> Function({
    required String id,
    required bool isRoute,
  })?
  loader;

  @override
  State<TrackDetailPage> createState() => TrackDetailPageState();
}

class TrackDetailPageState extends State<TrackDetailPage> {
  TrackDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _mapInteracting = false;
  int _request = 0;
  int? _selectedWaypoint;
  bool _showMedia = false;
  List<RideMediaRecord> _media = const [];
  final _sheetHeight = ValueNotifier<double>(0);
  final _sheet = MapDetailSheetController();
  final ValueNotifier<RouteCursor?> _cursor = ValueNotifier(null);
  Future<void>? _detailLoad;

  void republishMap() => _publishMap();

  @visibleForTesting
  RouteCursor? get debugCursor => _cursor.value;

  @override
  void dispose() {
    RideMediaStore.instance.removeListener(_onRideMedia);
    _cursor.removeListener(_publishMap);
    _sheetHeight.dispose();
    _cursor.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _cursor.addListener(_publishMap);
    RideMediaStore.instance.addListener(_onRideMedia);
    _detailLoad = _load(initial: true);
    _loadRideMedia();
    WidgetsBinding.instance.addPostFrameCallback((_) => _publishMap());
  }

  @override
  void didUpdateWidget(covariant TrackDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.ride.id != widget.item.ride.id ||
        oldWidget.isRoute != widget.isRoute) {
      _showMedia = false;
      _media = widget.isRoute
          ? const []
          : RideMediaStore.instance.forActivity(widget.item.ride.id);
      _detailLoad = _load();
      _loadRideMedia();
    }
  }

  RideMediaWindow? get _mediaWindow {
    return rideMediaWindow(
      startedAt: widget.item.ride.startedAt,
      durationS: _detail?.durationS ?? widget.item.ride.durationS,
      elapsedS: _detail?.elapsedS ?? widget.item.ride.elapsedS,
    );
  }

  bool get _canAddMedia {
    if (widget.isRoute || kIsWeb) return false;
    return _mediaWindow != null;
  }

  void _loadRideMedia() {
    if (widget.isRoute || !AuthService.isLoggedIn) return;
    unawaited(RideMediaStore.instance.refresh(widget.item.ride.id));
  }

  void _onRideMedia() {
    if (!mounted || widget.isRoute) return;
    final next = RideMediaStore.instance.forActivity(widget.item.ride.id);
    setState(() {
      _media = next;
      if (next.isEmpty) _showMedia = false;
    });
  }

  Future<void> _openMediaPicker() async {
    if (widget.item.ride.elapsedS == null && _detail?.elapsedS == null) {
      await _detailLoad;
    }
    if (!mounted) return;
    final window = _mediaWindow;
    if (window == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => RideMediaPickerPage(
          activityId: widget.item.ride.id,
          window: window,
        ),
      ),
    );
  }

  Future<void> _load({bool initial = false}) async {
    final request = ++_request;
    _cursor.value = null;
    final custom = widget.loader;
    if (custom != null) {
      if (!initial && mounted) {
        setState(() {
          _loading = true;
          _error = null;
          _detail = null;
        });
      }
      try {
        final detail = await custom(
          id: widget.item.ride.id,
          isRoute: widget.isRoute,
        );
        if (!mounted || request != _request) return;
        setState(() {
          _detail = detail;
          _loading = false;
        });
        _publishMap();
        _cursor.value = null;
      } catch (error) {
        if (!mounted || request != _request) return;
        setState(() {
          _loading = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
      return;
    }
    final store = TrackDetailStore.instance;
    final cached = store.get(widget.item.ride.id, isRoute: widget.isRoute);
    if (!initial && mounted) {
      setState(() {
        _error = null;
        _detail = cached;
        _loading = cached == null;
      });
    } else if (cached != null && mounted) {
      setState(() {
        _detail = cached;
        _loading = false;
      });
    }
    try {
      await store.hydrate(widget.item.ride.id, isRoute: widget.isRoute);
      if (!mounted || request != _request) return;
      final hydrated = store.get(widget.item.ride.id, isRoute: widget.isRoute);
      if (hydrated != null) {
        setState(() {
          _detail = hydrated;
          _loading = false;
        });
        _publishMap();
      }
      final detail = await store.refresh(
        widget.item.ride.id,
        isRoute: widget.isRoute,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
      _publishMap();
    } catch (error) {
      if (!mounted || request != _request) return;
      if (_detail != null) {
        setState(() => _loading = false);
        return;
      }
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void edit() {
    final detail = _detail;
    final line = detail?.coordinates ?? widget.item.preview;
    widget.onEdit(
      TrackBuilderSeed(
        waypoints: _shownWaypoints(),
        coordinates: [
          for (final point in line)
            if (point.length >= 2) point,
        ],
        elevationProfile: detail?.elevationProfile ?? const [],
        surfaceMix: detail?.surfaceMix ?? const [],
        routeId: widget.isRoute ? widget.item.ride.id : null,
        title: widget.item.ride.title,
        surface: detail?.surfacePref,
        directness: detail?.directnessPref,
        elevation: detail?.elevationPref,
        distanceM: detail?.distanceM,
        elevationM: detail?.elevationM,
        elevationLossM: detail?.elevationLossM,
        durationS: detail?.durationS,
      ),
    );
  }

  String get _title {
    final name = _detail?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    return widget.item.ride.title;
  }

  String? get _storyTitle {
    if (!widget.item.ride.hasCollection) return null;
    return widget.item.ride.storyTitle;
  }

  void _openStory() {
    final id = widget.item.ride.storyId;
    if (id == null || id.isEmpty) return;
    StoryDetailRequest.show(
      id,
      kind: widget.isRoute ? StoryKind.planned : StoryKind.travel,
    );
  }

  Future<void> _addToTravel() async {
    if (!AuthService.isLoggedIn) return;
    final id = widget.item.ride.id;
    if (id.isEmpty) return;
    final planned = widget.isRoute;
    final assigned = await StoryPickerSheet.show(
      context,
      kind: planned ? StoryKind.planned : StoryKind.travel,
    );
    if (assigned == null || !mounted) return;
    try {
      final result = planned
          ? await ApiService().assignRoutes(
              storyId: assigned,
              payload: {
                'route_ids': [id],
              },
            )
          : await ApiService().assignActivities(
              storyId: assigned,
              payload: {
                'activity_ids': [id],
              },
            );
      final count = (result['assigned'] as num?)?.toInt() ?? 1;
      if (!planned) RideMapRefresh.notify();
      StoryCatalogRefresh.notify(storyId: assigned, dropMap: true);
      if (!mounted) return;
      final noun = planned
          ? (count == 1 ? 'route' : 'routes')
          : (count == 1 ? 'ride' : 'rides');
      final destination = planned ? 'planned travel' : 'travel';
      AppBanner.show(context, 'Added $count $noun to $destination');
    } catch (e) {
      if (!mounted) return;
      AppBanner.show(
        context,
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  String get _subtitle {
    final ride = widget.item.ride;
    final date = ride.dateTimeLabel;
    if (date != null && date.isNotEmpty) return date;
    if (widget.isRoute) return ride.durationLabel ?? '';
    return '';
  }

  RouteAlong? get _along =>
      RouteAlong.fromLngLats(_detail?.coordinates ?? widget.item.preview);

  List<InlineSpan> _elevationInfo(TrackDetail? detail) {
    final spans = <InlineSpan>[];
    void add(IconData icon, String label, String semantics) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: ' · '));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(icon, semanticLabel: semantics),
        ),
      );
      spans.add(TextSpan(text: ' $label'));
    }

    final gain = detail?.elevationM;
    final loss = detail?.elevationLossM;
    if (gain != null) add(Icons.arrow_upward, '${gain.round()} m', 'gained');
    if (loss != null) add(Icons.arrow_downward, '${loss.round()} m', 'lost');
    return spans;
  }

  List<InlineSpan> _sensorInfo(List<SensorSample> samples, String unit) {
    if (samples.length < 2) return const [];
    var peak = samples.first.value;
    var weighted = 0.0;
    var span = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final value = samples[i].value;
      if (value > peak) peak = value;
      if (i == 0) continue;
      final distance = (samples[i].distanceM - samples[i - 1].distanceM).abs();
      if (distance <= 0) continue;
      weighted += (samples[i - 1].value + value) / 2 * distance;
      span += distance;
    }
    final avg = span > 0
        ? weighted / span
        : samples.map((sample) => sample.value).reduce((a, b) => a + b) /
              samples.length;
    return [
      TextSpan(text: 'avg ${avg.round()} $unit · max ${peak.round()} $unit'),
    ];
  }

  RouteCursor? _decorate(RouteCursor? cursor) {
    if (cursor == null) return null;
    final detail = _detail;
    return cursor.withSensors(
      heartRateBpm: sensorValueAt(
        detail?.hrProfile ?? const [],
        cursor.distanceM,
      ),
      powerW: sensorValueAt(detail?.powerProfile ?? const [], cursor.distanceM),
      speedKmh: sensorValueAt(
        detail?.speedProfile ?? const [],
        cursor.distanceM,
      ),
    );
  }

  void _setCursorFromElevation(double distanceM) {
    final along = _along;
    if (along == null) {
      final coords = _detail?.coordinates ?? widget.item.preview;
      final point = coords.isNotEmpty ? coords.first : const [0.0, 0.0];
      _cursor.value = _decorate(
        RouteCursor(
          distanceM: distanceM,
          lng: point[0],
          lat: point[1],
          elevationM: elevationAt(
            _detail?.elevationProfile ?? const [],
            distanceM,
          ),
        ),
      );
      return;
    }
    final next = along.cursorForProfileDistance(
      distanceM,
      _detail?.elevationProfile ?? const [],
    );
    if (next != null) _cursor.value = _decorate(next);
  }

  void _publishMap() {
    final onMapChanged = widget.onMapChanged;
    if (onMapChanged == null || !mounted) return;
    final line = [
      for (final point in _detail?.coordinates ?? widget.item.preview)
        if (point.length >= 2) point,
    ];
    final shown = _shownWaypoints();
    final index = _selectedWaypoint;
    List<double>? focus;
    if (index != null && index >= 0 && index < shown.length) {
      focus = shown[index].lngLat;
    }
    onMapChanged(
      DetailMapView(
        lines: [line],
        waypoints: shown,
        routeColor: widget.item.routeColor,
        cursor: _cursor.value,
        selectedWaypoint: _selectedWaypoint,
        sheetHeight: _sheetHeight.value,
        focus: focus,
      ),
    );
  }

  void _onSheetHeight(double height) {
    if ((_sheetHeight.value - height).abs() >= 1) {
      _sheetHeight.value = height;
    }
    _publishMap();
  }

  void _recenter() {
    setState(() => _selectedWaypoint = null);
    _publishMap();
    widget.onRecenter?.call();
  }

  void _revealWaypoint(int index) {
    setState(() => _selectedWaypoint = index);
    final shown = _shownWaypoints();
    if (index >= 0 && index < shown.length) {
      _setCursorFromMap(lng: shown[index].lng, lat: shown[index].lat);
    }
    _sheet.peek();
    _publishMap();
  }

  /// Same points the route builder opens with: every saved waypoint, or a
  /// sample of the ride line when only the start and finish were stored.
  List<RouteWaypoint> _shownWaypoints() {
    final detail = _detail;
    final line = detail?.coordinates ?? widget.item.preview;
    final stored = detail?.waypoints ?? const <List<double>>[];
    final source = widget.isRoute
        ? editWaypoints(
            stored: stored,
            line: line,
            distanceM: detail?.distanceM,
          )
        : sampleLngLats(line.length >= 2 ? line : stored, maxRouteWaypoints);
    return [
      for (final point in source)
        if (point.length >= 2) RouteWaypoint(lng: point[0], lat: point[1]),
    ];
  }

  void _setCursorFromMap({required double lng, required double lat}) {
    final along = _along;
    if (along == null) return;
    _cursor.value = _decorate(
      along.cursorForLngLat(lng, lat, _detail?.elevationProfile ?? const []),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.item.ride;
    final detail = _detail;
    final bottom = MediaQuery.paddingOf(context).bottom + 24;
    final insets = StoryHeroLayout.cardEdgeInset;
    final chartStyle = DetailChartStyle.theme(context);
    final waypoints = _shownWaypoints();
    final mediaLine = [
      for (final point in _detail?.coordinates ?? widget.item.preview)
        if (point.length >= 2) point,
    ];
    return Stack(
      children: [
        if (!widget.isRoute)
          Positioned.fill(
            child: ValueListenableBuilder<double>(
              valueListenable: _sheetHeight,
              builder: (context, height, _) {
                return RideMediaStage(
                  items: _media,
                  showMedia: _showMedia,
                  sheetHeight: height,
                  line: mediaLine,
                  colorHex: widget.item.routeColor,
                  onToggle: () => setState(() => _showMedia = !_showMedia),
                );
              },
            ),
          ),
        MapDetailSheet(
          controller: _sheet,
          onHeightChanged: _onSheetHeight,
          builder: (context, scrollController) {
            return CustomScrollView(
              controller: scrollController,
              physics: _mapInteracting
                  ? const NeverScrollableScrollPhysics()
                  : const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: DetailHeroHeader(
                    imageUrl: null,
                    title: _title,
                    subtitle: _subtitle,
                    storyTitle: _storyTitle,
                    storyColor: widget.item.routeColor,
                    onStoryTap: _openStory,
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    insets,
                    16,
                    insets,
                    DetailSectionCard.gap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: TrackStatsGrid(
                      distanceM: detail?.distanceM ?? ride.distanceM,
                      durationS: detail?.durationS ?? ride.durationS,
                      elevationM: detail?.elevationM ?? ride.elevationM,
                      isRoute: widget.isRoute,
                      cardColor: DetailScreenPalette.cardColor(context),
                      textColor: DetailScreenPalette.textColor(context),
                      textSecondaryColor:
                          DetailScreenPalette.textSecondaryColor(context),
                    ),
                  ),
                ),
                if (_error != null)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      insets,
                      0,
                      insets,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    insets,
                    0,
                    insets,
                    DetailSectionCard.gap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: DetailSectionCard(
                      title: 'Elevation',
                      titleInfo: _elevationInfo(detail),
                      child: ValueListenableBuilder<RouteCursor?>(
                        valueListenable: _cursor,
                        builder: (context, cursor, _) {
                          return ElevationProfileChart(
                            samples: detail?.elevationProfile ?? const [],
                            waypoints: waypointMarksOnProfile(
                              waypoints: waypoints,
                              coordinates:
                                  detail?.coordinates ?? widget.item.preview,
                              profile: detail?.elevationProfile ?? const [],
                            ),
                            loading: _loading,
                            style: chartStyle,
                            framed: false,
                            showTitle: false,
                            lineColor: RideLineStyle.parse(
                              widget.item.routeColor,
                            ),
                            cursorDistanceM: cursor?.distanceM,
                            onCursor: _setCursorFromElevation,
                            selectedWaypoint: _selectedWaypoint,
                            endsOnly: true,
                            onWaypointTap: _revealWaypoint,
                            onInteracting: (active) {
                              if (_mapInteracting == active) return;
                              setState(() => _mapInteracting = active);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if ((detail?.speedProfile.length ?? 0) >= 2 ||
                    (_loading && detail == null))
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      insets,
                      0,
                      insets,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: DetailSectionCard(
                        title: 'Speed',
                        titleInfo: _sensorInfo(
                          detail?.speedProfile ?? const [],
                          'km/h',
                        ),
                        child: ValueListenableBuilder<RouteCursor?>(
                          valueListenable: _cursor,
                          builder: (context, cursor, _) {
                            return DistanceSeriesChart(
                              key: const ValueKey('speed-chart'),
                              samples: detail?.speedProfile ?? const [],
                              formatValue: formatSpeed,
                              formatTick: (value) => '${value.round()}',
                              seriesTitle: 'Speed',
                              loading: _loading,
                              style: chartStyle,
                              lineColor: const Color(0xFF3E6B8A),
                              cursorDistanceM: cursor?.distanceM,
                              onCursor: _setCursorFromElevation,
                              onInteracting: (active) {
                                if (_mapInteracting == active) return;
                                setState(() => _mapInteracting = active);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                if ((detail?.hrProfile.length ?? 0) >= 2 ||
                    (_loading && detail == null))
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      insets,
                      0,
                      insets,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: DetailSectionCard(
                        title: 'Heart rate',
                        titleInfo: _sensorInfo(
                          detail?.hrProfile ?? const [],
                          'bpm',
                        ),
                        child: ValueListenableBuilder<RouteCursor?>(
                          valueListenable: _cursor,
                          builder: (context, cursor, _) {
                            return DistanceSeriesChart(
                              key: const ValueKey('heart-rate-chart'),
                              samples: detail?.hrProfile ?? const [],
                              formatValue: formatHeartRate,
                              formatTick: (value) => '${value.round()}',
                              seriesTitle: 'Heart rate',
                              loading: _loading,
                              style: chartStyle,
                              lineColor: const Color(0xFFB94A48),
                              cursorDistanceM: cursor?.distanceM,
                              onCursor: _setCursorFromElevation,
                              onInteracting: (active) {
                                if (_mapInteracting == active) return;
                                setState(() => _mapInteracting = active);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                if ((detail?.powerProfile.length ?? 0) >= 2 ||
                    (_loading && detail == null))
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      insets,
                      0,
                      insets,
                      DetailSectionCard.gap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: DetailSectionCard(
                        title: 'Power',
                        child: ValueListenableBuilder<RouteCursor?>(
                          valueListenable: _cursor,
                          builder: (context, cursor, _) {
                            return DistanceSeriesChart(
                              key: const ValueKey('power-chart'),
                              samples: detail?.powerProfile ?? const [],
                              formatValue: formatPowerW,
                              formatTick: (value) => '${value.round()}',
                              seriesTitle: 'Power',
                              loading: _loading,
                              style: chartStyle,
                              lineColor: const Color(0xFFC47B2B),
                              cursorDistanceM: cursor?.distanceM,
                              onCursor: _setCursorFromElevation,
                              onInteracting: (active) {
                                if (_mapInteracting == active) return;
                                setState(() => _mapInteracting = active);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    insets,
                    0,
                    insets,
                    DetailSectionCard.gap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: DetailSectionCard(
                      title: 'Surface',
                      child: SurfaceMixChart(
                        shares: detail?.surfaceMix ?? const [],
                        loading: _loading,
                        style: chartStyle,
                        framed: false,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(insets, 0, insets, bottom),
                  sliver: SliverToBoxAdapter(
                    child: DetailSectionCard(
                      title: 'Waypoints',
                      child: _loading
                          ? const SizedBox(
                              height: 72,
                              child: PulsePlaceholder.image(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(12),
                                ),
                              ),
                            )
                          : WaypointList(
                              waypoints: waypoints,
                              selectedIndex: _selectedWaypoint,
                              onTap: _revealWaypoint,
                            ),
                    ),
                  ),
                ),
              ],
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
              onEdit: widget.isRoute ? edit : null,
              overflowActions: [
                if (AuthService.isLoggedIn)
                  DetailOverflowAction(
                    label: widget.isRoute
                        ? 'Add to planned travel'
                        : 'Add to travel',
                    icon: Icons.auto_stories_rounded,
                    onTap: () => unawaited(_addToTravel()),
                    actionKey: ValueKey(
                      widget.isRoute
                          ? 'detail-overflow-add-to-planned'
                          : 'detail-overflow-add-to-travel',
                    ),
                  ),
                if (_canAddMedia)
                  DetailOverflowAction(
                    label: 'Add media',
                    icon: Icons.add_a_photo_rounded,
                    onTap: () => unawaited(_openMediaPicker()),
                    actionKey: const ValueKey('detail-overflow-add-media'),
                  ),
                if (!widget.isRoute)
                  DetailOverflowAction(
                    label: 'Make route',
                    icon: Icons.alt_route_rounded,
                    onTap: edit,
                    actionKey: const ValueKey('detail-overflow-make-route'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
