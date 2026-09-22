import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/ride_line_style.dart';
import '../rides/ride_stat_metric_card.dart';
import 'elevation_profile_chart.dart';
import 'route_along.dart';
import 'route_builder_controller.dart';
import 'surface_mix_chart.dart';

class RouteBuilderSheet extends StatefulWidget {
  const RouteBuilderSheet({
    super.key,
    required this.controller,
    this.onHeightChanged,
    this.cursor,
    this.onCursor,
  });

  final RouteBuilderController controller;
  final ValueChanged<double>? onHeightChanged;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;

  static const double maxFraction = 0.90;
  static const double _handleHeight = 20;
  static const EdgeInsets _overviewPadding = EdgeInsets.fromLTRB(16, 12, 16, 16);
  static const double _overviewGap = 16;
  static const double _fitGap = 16;
  static const Duration _extentAnimation = Duration(milliseconds: 280);

  static const double _statsSlack = 8;

  static double _chromeHeight(MediaQueryData media) =>
      _handleHeight + media.padding.bottom;

  static double _statsHeight(MediaQueryData media) {
    return TrackStatsGrid.heightForWidth(
      media.size.width - _overviewPadding.horizontal,
    );
  }

  static double _elevationCardHeight() {
    return DetailSectionCard.chromeHeight() + ElevationProfileChart.height;
  }

  static double _statsMinHeight(MediaQueryData media) {
    return _handleHeight +
        _overviewPadding.top +
        _statsHeight(media) +
        _statsSlack;
  }

  /// Handle only, or handle plus the three stat cards when [withStats] is set.
  static double minFractionFor(MediaQueryData media, {bool withStats = false}) {
    final height = media.size.height;
    if (height <= 0) return 0.08;
    final pixels = withStats ? _statsMinHeight(media) : _chromeHeight(media);
    return (pixels / height).clamp(withStats ? 0.08 : 0.02, maxFraction);
  }

  static double peekFractionFor(MediaQueryData media) {
    final height = media.size.height;
    if (height <= 0) return 0.4;
    final min = minFractionFor(media, withStats: true);
    final content =
        _handleHeight +
        _overviewPadding.vertical +
        _statsHeight(media) +
        _overviewGap +
        _elevationCardHeight();
    return (content / height).clamp(min, maxFraction);
  }

  static double minHeight(BuildContext context, {bool withStats = false}) {
    final media = MediaQuery.of(context);
    return minFractionFor(media, withStats: withStats) * media.size.height;
  }

  static double peekHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    return peekFractionFor(media) * media.size.height;
  }

  /// Bottom camera padding so a route sits in the map above the open drawer.
  static double fitBottomInsetFor(MediaQueryData media) =>
      peekFractionFor(media) * media.size.height + _fitGap;

  @override
  State<RouteBuilderSheet> createState() => _RouteBuilderSheetState();
}

class _RouteBuilderSheetState extends State<RouteBuilderSheet> {
  final DraggableScrollableController _sheet = DraggableScrollableController();
  bool _didAutoExpand = false;

  @override
  void initState() {
    super.initState();
    _didAutoExpand = widget.controller.canPreview;
    widget.controller.addListener(_onController);
    _sheet.addListener(_emitHeight);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _emitHeight();
      _syncExtent();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _sheet.removeListener(_emitHeight);
    _sheet.dispose();
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    _syncExtent();
  }

  void _emitHeight() {
    if (!mounted || !_sheet.isAttached) return;
    final height = MediaQuery.sizeOf(context).height;
    if (height <= 0) return;
    widget.onHeightChanged?.call(_sheet.size * height);
  }

  bool get _shouldPeek => widget.controller.canPreview;

  double _minFraction([MediaQueryData? media]) {
    final query = media ?? MediaQuery.of(context);
    return RouteBuilderSheet.minFractionFor(query, withStats: _shouldPeek);
  }

  void _syncExtent() {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    if (_shouldPeek) {
      if (_didAutoExpand) return;
      _didAutoExpand = true;
      _animateTo(RouteBuilderSheet.peekFractionFor(media));
      return;
    }
    if (!_didAutoExpand) return;
    _didAutoExpand = false;
    _animateTo(_minFraction(media));
  }

  void _animateTo(double fraction) {
    if (!_sheet.isAttached) return;
    final next = fraction.clamp(
      _minFraction(),
      RouteBuilderSheet.maxFraction,
    );
    unawaited(() async {
      try {
        await _sheet.animateTo(
          next,
          duration: RouteBuilderSheet._extentAnimation,
          curve: Curves.easeOutCubic,
        );
      } catch (_) {}
    }());
  }

  void _nudgeSheet(double deltaDy) {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    final height = media.size.height;
    if (height <= 0) return;
    final min = _minFraction(media);
    final next = (_sheet.size - deltaDy / height).clamp(
      min,
      RouteBuilderSheet.maxFraction,
    );
    _sheet.jumpTo(next);
  }

  void _snapSheet() {
    if (!_sheet.isAttached) return;
    final media = MediaQuery.of(context);
    final min = _minFraction(media);
    final peek = RouteBuilderSheet.peekFractionFor(media);
    const max = RouteBuilderSheet.maxFraction;
    final size = _sheet.size;
    final targets = <double>[min, if ((peek - min).abs() > 0.02) peek, max];
    var best = targets.first;
    var bestDist = (size - best).abs();
    for (final target in targets.skip(1)) {
      final dist = (size - target).abs();
      if (dist < bestDist) {
        best = target;
        bestDist = dist;
      }
    }
    _animateTo(best);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final min = _minFraction(media);
    final peek = RouteBuilderSheet.peekFractionFor(media);
    final snapSizes = [
      if ((peek - min).abs() > 0.02 && peek < RouteBuilderSheet.maxFraction)
        peek,
    ];
    return DraggableScrollableSheet(
      controller: _sheet,
      minChildSize: min,
      initialChildSize: _shouldPeek ? peek : min,
      maxChildSize: RouteBuilderSheet.maxFraction,
      snap: snapSizes.isNotEmpty,
      snapSizes: snapSizes.isEmpty ? null : snapSizes,
      shouldCloseOnMinExtent: false,
      builder: (context, scrollController) {
        return Material(
          key: const ValueKey('route-builder-sheet-panel'),
          color: Theme.of(context).scaffoldBackgroundColor,
          elevation: 8,
          shadowColor: Colors.black26,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerMove: (event) {
                  if (event.delta.dy.abs() < event.delta.dx.abs()) return;
                  _nudgeSheet(event.delta.dy);
                },
                onPointerUp: (_) => _snapSheet(),
                child: SizedBox(
                  key: const ValueKey('route-builder-sheet-handle'),
                  width: double.infinity,
                  height: RouteBuilderSheet._handleHeight,
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) {
                      return _OverviewBody(
                        controller: widget.controller,
                        scrollController: scrollController,
                        cursor: widget.cursor,
                        onCursor: widget.onCursor,
                      );
                  },
                ),
              ),
            ],
          ),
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
  });

  final RouteBuilderController controller;
  final ScrollController scrollController;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scrollController,
      padding: RouteBuilderSheet._overviewPadding,
      children: [
        _StatsBlock(controller: controller),
        const SizedBox(height: RouteBuilderSheet._overviewGap),
        _ElevationCard(
          controller: controller,
          cursor: cursor,
          onCursor: onCursor,
        ),
        const SizedBox(height: 12),
        DetailSectionCard(
          title: 'Surface',
          child: SurfaceMixChart(
            shares: controller.surfaceMix,
            loading: controller.loading && controller.canPreview,
            style: DetailChartStyle.theme(context),
            framed: false,
          ),
        ),
        const SizedBox(height: 12),
        _WaypointsCard(controller: controller),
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
    if (controller.loading) {
      final height = TrackStatsGrid.heightForWidth(
        MediaQuery.sizeOf(context).width -
            RouteBuilderSheet._overviewPadding.horizontal,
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
  });

  final RouteBuilderController controller;
  final ValueNotifier<RouteCursor?>? cursor;
  final ValueChanged<double>? onCursor;

  @override
  Widget build(BuildContext context) {
    if (controller.loading) {
      return SizedBox(
        height: RouteBuilderSheet._elevationCardHeight(),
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
  const _WaypointsCard({required this.controller});

  final RouteBuilderController controller;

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
                final isStart = index == 0;
                final isFinish =
                    waypoints.length > 1 && index == waypoints.length - 1;
                return Padding(
                  key: ValueKey('wp-${point.id}'),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: isStart
                              ? Icon(
                                  Icons.flag_rounded,
                                  size: 18,
                                  color: DetailScreenPalette.textColor(context),
                                )
                              : isFinish
                              ? Icon(
                                  Icons.sports_score_rounded,
                                  size: 18,
                                  color: DetailScreenPalette.textColor(context),
                                )
                              : null,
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
                                    color: DetailScreenPalette.textColor(
                                      context,
                                    ),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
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
