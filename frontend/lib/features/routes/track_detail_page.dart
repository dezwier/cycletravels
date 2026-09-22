import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../theme/map_chrome_theme.dart';
import '../rides/ride_list_tile.dart';
import 'elevation_profile_chart.dart';
import 'route_builder_controller.dart';
import 'route_stat_badges.dart';
import 'surface_mix_chart.dart';
import 'track_detail_map.dart';
import 'waypoint_insert.dart';
import 'waypoint_list.dart';

/// Full screen for one past ride or saved route.
class TrackDetailPage extends StatefulWidget {
  const TrackDetailPage({
    super.key,
    required this.item,
    required this.isRoute,
    required this.onEdit,
    this.loader,
  });

  final ActivityListItem item;
  final bool isRoute;
  final ValueChanged<TrackBuilderSeed> onEdit;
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

  @override
  void initState() {
    super.initState();
    unawaited(_load(initial: true));
  }

  @override
  void didUpdateWidget(covariant TrackDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.ride.id != widget.item.ride.id ||
        oldWidget.isRoute != widget.isRoute) {
      unawaited(_load());
    }
  }

  Future<void> _load({bool initial = false}) async {
    final request = ++_request;
    if (!initial && mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _detail = null;
      });
    }
    try {
      final load =
          widget.loader ??
          ({required String id, required bool isRoute}) {
            return RouteBuilderApiService().fetchDetail(
              id: id,
              isRoute: isRoute,
            );
          };
      final detail = await load(
        id: widget.item.ride.id,
        isRoute: widget.isRoute,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void edit() {
    final detail = _detail;
    final line = detail?.coordinates ?? widget.item.preview;
    final stored = detail?.waypoints ?? const <List<double>>[];
    final source = widget.isRoute && stored.length >= 2
        ? stored
        : sampleLngLats(line.length >= 2 ? line : stored, maxRouteWaypoints);
    widget.onEdit(
      TrackBuilderSeed(
        waypoints: [
          for (final point in source)
            if (point.length >= 2) RouteWaypoint(lng: point[0], lat: point[1]),
        ],
        routeId: widget.isRoute ? widget.item.ride.id : null,
        title: widget.item.ride.title,
        surface: detail?.surfacePref,
        directness: detail?.directnessPref,
        elevation: detail?.elevationPref,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.item.ride;
    final detail = _detail;
    final bottom = ShellOverlayPanel.contentBottomInset(context);
    final waypoints = [
      for (final point in detail?.waypoints ?? const <List<double>>[])
        if (point.length >= 2) RouteWaypoint(lng: point[0], lat: point[1]),
    ];
    return ColoredBox(
      color: MapChromeTheme.parchment,
      child: CustomScrollView(
        physics: _mapInteracting
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  detail?.name.isNotEmpty == true ? detail!.name : ride.title,
                  style: const TextStyle(
                    color: MapChromeTheme.brownText,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                if (ride.metaChips.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    ride.metaChips.join(' · '),
                    style: const TextStyle(
                      color: MapChromeTheme.labelMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  elevation: 2,
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: TrackDetailMap(
                    coordinates: detail?.coordinates ?? widget.item.preview,
                    waypoints: waypoints,
                    routeColor: widget.item.routeColor,
                    minLat: detail?.minLat ?? widget.item.minLat,
                    maxLat: detail?.maxLat ?? widget.item.maxLat,
                    minLng: detail?.minLng ?? widget.item.minLng,
                    maxLng: detail?.maxLng ?? widget.item.maxLng,
                    loading: _loading && (detail == null),
                    onInteracting: (active) {
                      if (_mapInteracting == active) return;
                      setState(() => _mapInteracting = active);
                    },
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const SizedBox(
                    height: RouteStatBadges.rowHeight,
                    child: PulsePlaceholder.image(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  )
                else
                  RouteStatBadges(
                    distanceM: detail?.distanceM ?? ride.distanceM,
                    durationS: detail?.durationS ?? ride.durationS,
                    elevationM: detail?.elevationM ?? ride.elevationM,
                    elevationLossM: detail?.elevationLossM,
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: MapChromeTheme.leather,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                ElevationProfileChart(
                  samples: detail?.elevationProfile ?? const [],
                  loading: _loading,
                ),
                const SizedBox(height: 12),
                SurfaceMixChart(
                  shares: detail?.surfaceMix ?? const [],
                  loading: _loading,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Waypoints',
                  style: TextStyle(
                    color: MapChromeTheme.brownText,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                if (_loading)
                  const SizedBox(
                    height: 72,
                    child: PulsePlaceholder.image(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  )
                else
                  WaypointList(waypoints: waypoints),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
