import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/map_detail_sheet.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/ride_line_style.dart';
import '../rides/ride_stat_metric_card.dart';
import 'elevation_profile_chart.dart';
import 'route_along.dart';
import 'route_builder_controller.dart';
import 'surface_mix_chart.dart';
import 'waypoint_insert.dart';

class RouteBuilderSheet extends StatefulWidget {
  const RouteBuilderSheet({
    super.key,
    required this.controller,
    this.onHeightChanged,
    this.cursor,
    this.onCursor,
    this.selectedWaypoint,
    this.onWaypointSelected,
  });

  final RouteBuilderController controller;
  final ValueChanged<double>? onHeightChanged;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;
  final int? selectedWaypoint;
  final ValueChanged<int>? onWaypointSelected;

  static const double maxFraction = MapDetailSheet.maxFraction;
  static const double fitGap = MapDetailSheet.fitGap;

  static double minFractionFor(MediaQueryData media) =>
      MapDetailSheet.minFractionFor(media);

  static double peekFractionFor(MediaQueryData media) =>
      MapDetailSheet.peekFractionFor(media);

  static double minHeight(BuildContext context) =>
      MapDetailSheet.minHeight(context);

  static double peekHeight(BuildContext context) =>
      MapDetailSheet.peekHeight(context);

  static double fitBottomInsetFor(MediaQueryData media) =>
      MapDetailSheet.fitBottomInsetFor(media);

  @override
  State<RouteBuilderSheet> createState() => _RouteBuilderSheetState();
}

class _RouteBuilderSheetState extends State<RouteBuilderSheet> {
  final MapDetailSheetController _sheet = MapDetailSheetController();
  ScrollController? _overviewScroll;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    setState(() {});
    if (!widget.controller.canPreview) {
      widget.onHeightChanged?.call(0);
    }
  }

  void _revealWaypoint(int index) {
    final scroll = _overviewScroll;
    if (scroll != null && scroll.hasClients) {
      unawaited(
        scroll.animateTo(
          0,
          duration: MapDetailSheet.extentAnimation,
          curve: Curves.easeOutCubic,
        ),
      );
    }
    _sheet.peek();
    widget.onWaypointSelected?.call(index);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.canPreview) {
      return const SizedBox.shrink();
    }
    return MapDetailSheet(
      controller: _sheet,
      onHeightChanged: widget.onHeightChanged,
      panelKey: const ValueKey('route-builder-sheet-panel'),
      handleKey: const ValueKey('route-builder-sheet-handle'),
      builder: (context, scrollController) {
        _overviewScroll = scrollController;
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            return _OverviewBody(
              controller: widget.controller,
              scrollController: scrollController,
              cursor: widget.cursor,
              onCursor: widget.onCursor,
              selectedWaypoint: widget.selectedWaypoint,
              onWaypointSelected: widget.onWaypointSelected == null
                  ? null
                  : _revealWaypoint,
            );
          },
        );
      },
    );
  }
}

class _OverviewBody extends StatelessWidget {
  const _OverviewBody({
    required this.controller,
    required this.scrollController,
    this.cursor,
    this.onCursor,
    this.selectedWaypoint,
    this.onWaypointSelected,
  });

  final RouteBuilderController controller;
  final ScrollController scrollController;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;
  final int? selectedWaypoint;
  final ValueChanged<int>? onWaypointSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      padding: MapDetailSheet.overviewPadding,
      children: [
        _StatsBlock(controller: controller),
        const SizedBox(height: MapDetailSheet.overviewGap),
        _ElevationCard(
          controller: controller,
          cursor: cursor,
          onCursor: onCursor,
          selectedWaypoint: selectedWaypoint,
          onWaypointTap: onWaypointSelected,
        ),
        const SizedBox(height: DetailSectionCard.gap),
        DetailSectionCard(
          title: 'Surface',
          child: SurfaceMixChart(
            shares: controller.surfaceMix,
            loading: controller.loading && controller.surfaceMix.isEmpty,
            style: DetailChartStyle.theme(context),
            framed: false,
          ),
        ),
        const SizedBox(height: DetailSectionCard.gap),
        _WaypointsCard(
          controller: controller,
          selectedIndex: selectedWaypoint,
          onSelect: onWaypointSelected,
        ),
      ],
    );
  }
}

class _StatsBlock extends StatelessWidget {
  const _StatsBlock({required this.controller});

  final RouteBuilderController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.error != null && controller.error!.isNotEmpty) {
      return Text(
        controller.error!,
        style: TextStyle(
          color: Theme.of(context).colorScheme.error,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if (controller.loading && controller.distanceM == null) {
      final height = TrackStatsGrid.heightForWidth(
        MediaQuery.sizeOf(context).width -
            MapDetailSheet.overviewPadding.horizontal,
      );
      return SizedBox(
        height: height,
        width: double.infinity,
        child: Row(
          children: [
            for (var i = 0; i < TrackStatsGrid.columns; i++) ...[
              if (i > 0) const SizedBox(width: TrackStatsGrid.spacing),
              const Expanded(
                child: PulsePlaceholder.image(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
              ),
            ],
          ],
        ),
      );
    }
    if (!controller.hasStart) {
      return Text(
        'Tap the map to set a start',
        style: TextStyle(
          color: DetailScreenPalette.textSecondaryColor(context),
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      );
    }
    if (!controller.canPreview) {
      return Text(
        'Tap to add a waypoint',
        style: TextStyle(
          color: DetailScreenPalette.textSecondaryColor(context),
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      );
    }
    return TrackStatsGrid(
      distanceM: controller.distanceM,
      durationS: controller.durationS,
      elevationM: controller.elevationM,
      isRoute: true,
      cardColor: DetailScreenPalette.cardColor(context),
      textColor: DetailScreenPalette.textColor(context),
      textSecondaryColor: DetailScreenPalette.textSecondaryColor(context),
    );
  }
}

class _ElevationCard extends StatelessWidget {
  const _ElevationCard({
    required this.controller,
    this.cursor,
    this.onCursor,
    this.selectedWaypoint,
    this.onWaypointTap,
  });

  final RouteBuilderController controller;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;
  final int? selectedWaypoint;
  final ValueChanged<int>? onWaypointTap;

  @override
  Widget build(BuildContext context) {
    if (controller.loading && controller.elevationProfile.length < 2) {
      return SizedBox(
        height: MapDetailSheet.elevationCardHeight(),
        width: double.infinity,
        child: const PulsePlaceholder.image(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      );
    }
    Widget chart(RouteCursor? value) {
      return ElevationProfileChart(
        samples: controller.elevationProfile,
        waypoints: waypointMarksOnProfile(
          waypoints: controller.waypoints,
          coordinates: controller.coordinates,
          profile: controller.elevationProfile,
        ),
        loading: false,
        style: DetailChartStyle.theme(context),
        framed: false,
        showTitle: false,
        lineColor: RideLineStyle.defaultColor,
        cursorDistanceM: value?.distanceM,
        onCursor: onCursor,
        selectedWaypoint: selectedWaypoint,
        endsOnly: true,
        onWaypointTap: onWaypointTap,
      );
    }

    final notifier = cursor;
    return DetailSectionCard(
      title: 'Elevation profile',
      child: notifier == null
          ? chart(null)
          : ValueListenableBuilder<RouteCursor?>(
              valueListenable: notifier,
              builder: (context, value, _) => chart(value),
            ),
    );
  }
}

class _WaypointsCard extends StatelessWidget {
  const _WaypointsCard({
    required this.controller,
    this.selectedIndex,
    this.onSelect,
  });

  final RouteBuilderController controller;
  final int? selectedIndex;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final waypoints = controller.waypoints;
    return DetailSectionCard(
      title: 'Waypoints',
      child: waypoints.isEmpty
          ? Text(
              'Tap the map to add waypoints',
              style: TextStyle(
                color: DetailScreenPalette.textSecondaryColor(context),
                fontSize: 13,
              ),
            )
          : ReorderableListView.builder(
              shrinkWrap: true,
              primary: false,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              buildDefaultDragHandles: false,
              itemCount: waypoints.length,
              onReorder: controller.reorder,
              proxyDecorator: (child, index, animation) {
                return Material(
                  elevation: 2,
                  color: DetailScreenPalette.cardColor(context),
                  borderRadius: BorderRadius.circular(10),
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final point = waypoints[index];
                final number = waypointBadgeLabel(index, waypoints.length);
                final text = DetailScreenPalette.textColor(context);
                return Padding(
                  key: ValueKey('wp-${point.id}'),
                  padding: EdgeInsets.zero,
                  child: SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        Expanded(
                          child: Material(
                            color: selectedIndex == index
                                ? text.withValues(alpha: 0.06)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              onTap: onSelect == null
                                  ? null
                                  : () => onSelect!(index),
                              borderRadius: BorderRadius.circular(8),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    child: Center(
                                      child: _WaypointBadge(
                                        number: number,
                                        index: index,
                                        total: waypoints.length,
                                        color: text,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: point.address == null
                                        ? const SizedBox(
                                            height: 14,
                                            child: PulsePlaceholder.image(
                                              borderRadius: BorderRadius.all(
                                                Radius.circular(4),
                                              ),
                                            ),
                                          )
                                        : Text(
                                            point.address!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: text,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _WaypointCircleButton(
                          tooltip: 'Remove waypoint',
                          icon: Icons.close_rounded,
                          onPressed: () => controller.removeAt(index),
                        ),
                        const SizedBox(width: 6),
                        ReorderableDragStartListener(
                          index: index,
                          child: const _WaypointCircleButton(
                            tooltip: 'Reorder waypoint',
                            icon: Icons.drag_handle_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _WaypointBadge extends StatelessWidget {
  const _WaypointBadge({
    required this.number,
    required this.index,
    required this.total,
    required this.color,
  });

  final String? number;
  final int index;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (number != null) {
      return Text(
        number!,
        style: TextStyle(
          color: color.withValues(alpha: 0.7),
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    final icon = index <= 0
        ? Icons.flag_rounded
        : (total > 1 && index == total - 1)
        ? Icons.sports_score_rounded
        : null;
    return Icon(icon ?? Icons.flag_rounded, size: 18, color: color);
  }
}

class _WaypointCircleButton extends StatelessWidget {
  const _WaypointCircleButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    Widget face = Center(
      child: Icon(icon, size: 15, color: MapChromeTheme.cream),
    );
    if (onPressed != null) {
      face = Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          splashColor: MapChromeTheme.brassLight.withValues(alpha: 0.25),
          child: face,
        ),
      );
    }
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 30,
        height: 30,
        child: DecoratedBox(
          decoration: MapChromeDecorations.brassCircle(
            dialFace: MapChromeTheme.dialFace,
            rimWidth: 1,
          ),
          child: face,
        ),
      ),
    );
  }
}
