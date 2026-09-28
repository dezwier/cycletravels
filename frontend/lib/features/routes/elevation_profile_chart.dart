import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../map/ride_line_style.dart';
import '../map/two_finger_map.dart';
import 'route_along.dart';
import 'waypoint_insert.dart';
import 'waypoint_map_style.dart';

class ElevationProfileChart extends StatefulWidget {
  const ElevationProfileChart({
    super.key,
    required this.samples,
    this.waypoints = const [],
    this.loading = false,
    this.style = DetailChartStyle.parchment,
    this.framed = true,
    this.showTitle = true,
    this.lineColor,
    this.cursorDistanceM,
    this.onCursor,
    this.onWaypointTap,
    this.selectedWaypoint,
    this.endsOnly = false,
    this.onInteracting,
    this.heartRateBpm,
    this.powerW,
    this.speedKmh,
    this.emptyLabel = 'Elevation profile appears after a route is drawn',
  });

  static const double height = 180;
  static const double leftAxis = 42;
  static const double bottomAxis = 22;
  static const double titleHeight = 20;

  final List<ElevationSample> samples;
  final List<ElevationSample> waypoints;
  final bool loading;
  final DetailChartStyle style;
  final bool framed;
  final bool showTitle;
  final Color? lineColor;
  final double? cursorDistanceM;
  final ValueChanged<double>? onCursor;
  final ValueChanged<int>? onWaypointTap;
  final int? selectedWaypoint;

  /// Ride and route detail charts draw only the start and finish.
  final bool endsOnly;
  final ValueChanged<bool>? onInteracting;
  final double? heartRateBpm;
  final double? powerW;
  final double? speedKmh;
  final String emptyLabel;

  @override
  State<ElevationProfileChart> createState() => _ElevationProfileChartState();
}

class _ElevationProfileChartState extends State<ElevationProfileChart> {
  double? _cursorDist;
  final GlobalKey _plotKey = GlobalKey();

  @override
  void didUpdateWidget(covariant ElevationProfileChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.samples, widget.samples)) {
      _cursorDist = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return SizedBox(
      height: ElevationProfileChart.height,
      width: double.infinity,
      child: widget.loading
          ? const PulsePlaceholder.image(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            )
          : widget.samples.length < 2
          ? _empty(style)
          : _chart(style),
    );
  }

  Widget _empty(DetailChartStyle style) {
    final text = Center(
      child: Text(
        widget.emptyLabel,
        textAlign: TextAlign.center,
        style: TextStyle(color: style.emptyText, fontSize: 12),
      ),
    );
    if (!widget.framed) return text;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.emptyFill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: text,
    );
  }

  Widget _chart(DetailChartStyle style) {
    final samples = widget.samples;
    final extents = _Extents.from(samples);
    final selected = _sampleAtDistance(
      samples,
      extents,
      widget.cursorDistanceM ?? _cursorDist,
    );
    return Column(
      children: [
        if (widget.showTitle)
          SizedBox(
            height: ElevationProfileChart.titleHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                selected == null
                    ? 'Elevation Profile'
                    : '${formatDistanceM(selected.distanceM)}  ·  ${formatElevationM(selected.elevationM)}',
                style: TextStyle(
                  color: style.title,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final plotSize = Size(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              final lineColor = widget.lineColor ?? style.accent;
              final plot = Stack(
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(
                    key: _plotKey,
                    painter: _ElevationPainter(
                      samples: samples,
                      extents: extents,
                      cursor: selected,
                      style: style,
                      lineColor: lineColor,
                    ),
                    child: const SizedBox.expand(),
                  ),
                  for (var i = 0; i < widget.waypoints.length; i++)
                    if (_showsWaypoint(i) && !_waypointEmphasized(i))
                      _WaypointIndexMark(
                        index: i + 1,
                        role: waypointRole(i, widget.waypoints.length),
                        offset: _plotOffset(
                          widget.waypoints[i],
                          extents,
                          plotSize,
                        ),
                        fill: lineColor,
                        ring: style.markerFill,
                      ),
                  for (var i = 0; i < widget.waypoints.length; i++)
                    if (_showsWaypoint(i) && _waypointEmphasized(i))
                      _WaypointIndexMark(
                        index: i + 1,
                        role: waypointRole(i, widget.waypoints.length),
                        offset: _plotOffset(
                          widget.waypoints[i],
                          extents,
                          plotSize,
                        ),
                        fill: lineColor,
                        ring: style.markerFill,
                        selected: true,
                      ),
                  if (selected != null && !widget.showTitle)
                    _cursorReadout(selected, extents, plotSize, style),
                ],
              );
              return RawGestureDetector(
                key: const ValueKey('elevation-profile-plot'),
                behavior: HitTestBehavior.opaque,
                gestures: {
                  HorizontalDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        HorizontalDragGestureRecognizer
                      >(() => HorizontalDragGestureRecognizer(), (instance) {
                        instance.onDown = (details) {
                          if (_waypointAt(details.globalPosition, extents) !=
                              null) {
                            return;
                          }
                          _setFromGlobal(details.globalPosition, extents);
                        };
                        instance.onStart = (details) {
                          widget.onInteracting?.call(true);
                          _setFromGlobal(details.globalPosition, extents);
                        };
                        instance.onUpdate = (details) {
                          _setFromGlobal(details.globalPosition, extents);
                        };
                        instance.onEnd = (_) {
                          widget.onInteracting?.call(false);
                          _clearCursorIfExternalTitle();
                        };
                        instance.onCancel = () {
                          widget.onInteracting?.call(false);
                          _clearCursorIfExternalTitle();
                        };
                      }),
                  TapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TapGestureRecognizer
                      >(() => TapGestureRecognizer(), (instance) {
                        instance.onTapDown = (details) {
                          final index = _waypointAt(
                            details.globalPosition,
                            extents,
                          );
                          if (index != null) {
                            widget.onWaypointTap?.call(index);
                            return;
                          }
                          _setFromGlobal(details.globalPosition, extents);
                        };
                      }),
                },
                child: plot,
              );
            },
          ),
        ),
      ],
    );
  }

  void _clearCursorIfExternalTitle() {
    if (widget.onCursor != null) return;
    if (widget.showTitle || _cursorDist == null) return;
    setState(() => _cursorDist = null);
  }

  Offset _plotOffset(ElevationSample sample, _Extents extents, Size size) {
    const left = ElevationProfileChart.leftAxis;
    const bottom = ElevationProfileChart.bottomAxis;
    final plotW = (size.width - left).clamp(1.0, size.width);
    final plotH = (size.height - bottom).clamp(1.0, size.height);
    final dx =
        left +
        plotW *
            ((sample.distanceM - extents.minDist) / extents.spanDist).clamp(
              0.0,
              1.0,
            );
    final dy =
        plotH *
        (1 -
            ((sample.elevationM - extents.lo) / (extents.hi - extents.lo))
                .clamp(0.0, 1.0));
    return Offset(dx, dy.clamp(0.0, plotH));
  }

  Widget _cursorReadout(
    ElevationSample selected,
    _Extents extents,
    Size size,
    DetailChartStyle style,
  ) {
    const left = ElevationProfileChart.leftAxis;
    const bottom = ElevationProfileChart.bottomAxis;
    final label = RouteCursorReadout.text(
      distanceM: selected.distanceM,
      elevationM: selected.elevationM,
      heartRateBpm: widget.heartRateBpm,
      powerW: widget.powerW,
      speedKmh: widget.speedKmh,
    );
    final labelWidth = RouteCursorReadout.layoutWidth(label);
    const labelHeight = RouteCursorReadout.height;
    final plotW = (size.width - left).clamp(1.0, size.width);
    final plotH = (size.height - bottom).clamp(1.0, size.height);
    final dx =
        left +
        plotW *
            ((selected.distanceM - extents.minDist) / extents.spanDist).clamp(
              0.0,
              1.0,
            );
    final dy =
        plotH *
        (1 - ((selected.elevationM - extents.lo) / (extents.hi - extents.lo)))
            .clamp(0.0, 1.0);
    final rightLimit = math.max(left, size.width - labelWidth);
    var leftPos = (dx - labelWidth / 2).clamp(left, rightLimit);
    var topPos = dy - labelHeight - 8;
    if (topPos < 0) topPos = dy + 10;
    return Positioned(
      left: leftPos,
      top: topPos,
      child: RouteCursorReadout(
        distanceM: selected.distanceM,
        elevationM: selected.elevationM,
        heartRateBpm: widget.heartRateBpm,
        powerW: widget.powerW,
        speedKmh: widget.speedKmh,
        foreground: style.title,
        background: style.markerFill.withValues(alpha: 0.94),
      ),
    );
  }

  bool _showsWaypoint(int index) {
    if (index < 0 || index >= widget.waypoints.length) return false;
    if (!widget.endsOnly) return true;
    if (index == widget.selectedWaypoint) return true;
    return waypointRole(index, widget.waypoints.length) != 'via';
  }

  /// Start and finish always show their icons. A via shows its number only
  /// while it is selected.
  bool _waypointEmphasized(int index) {
    if (waypointRole(index, widget.waypoints.length) != 'via') return true;
    return index == widget.selectedWaypoint;
  }

  int? _waypointAt(Offset global, _Extents extents) {
    if (widget.onWaypointTap == null || widget.waypoints.isEmpty) return null;
    final box = _plotKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final local = box.globalToLocal(global);
    int? best;
    var bestDistance = 16.0;
    for (var i = 0; i < widget.waypoints.length; i++) {
      if (!_showsWaypoint(i)) continue;
      final offset = _plotOffset(widget.waypoints[i], extents, box.size);
      final distance = (offset - local).distance;
      if (distance <= bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  void _setFromGlobal(Offset global, _Extents extents) {
    final box = _plotKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(global);
    final plotLeft = ElevationProfileChart.leftAxis;
    final plotWidth = (box.size.width - plotLeft).clamp(1.0, box.size.width);
    final x = (local.dx - plotLeft).clamp(0.0, plotWidth);
    final t = x / plotWidth;
    final dist = extents.minDist + t * extents.spanDist;
    if (widget.onCursor != null) {
      widget.onCursor!(dist);
    } else {
      setState(() => _cursorDist = dist);
    }
  }
}

class _Extents {
  const _Extents({
    required this.minEle,
    required this.maxEle,
    required this.minDist,
    required this.maxDist,
    required this.lo,
    required this.hi,
    required this.yTicks,
    required this.xTicks,
  });

  final double minEle;
  final double maxEle;
  final double minDist;
  final double maxDist;
  final double lo;
  final double hi;
  final List<double> yTicks;
  final List<double> xTicks;

  double get spanDist => maxDist - minDist <= 0 ? 1.0 : maxDist - minDist;

  static _Extents from(List<ElevationSample> samples) {
    var minEle = samples.first.elevationM;
    var maxEle = minEle;
    var minDist = samples.first.distanceM;
    var maxDist = minDist;
    for (final sample in samples) {
      if (sample.elevationM < minEle) minEle = sample.elevationM;
      if (sample.elevationM > maxEle) maxEle = sample.elevationM;
      if (sample.distanceM < minDist) minDist = sample.distanceM;
      if (sample.distanceM > maxDist) maxDist = sample.distanceM;
    }
    final yTicks = elevationYTicks(minEle, maxEle);
    final xTicks = distanceAxisTicks(minDist, maxDist);
    final lo = yTicks.first;
    final hi = yTicks.last <= lo ? lo + 1 : yTicks.last;
    return _Extents(
      minEle: minEle,
      maxEle: maxEle,
      minDist: minDist,
      maxDist: maxDist,
      lo: lo,
      hi: hi,
      yTicks: yTicks,
      xTicks: xTicks,
    );
  }
}

ElevationSample? _sampleAtDistance(
  List<ElevationSample> samples,
  _Extents extents,
  double? distance,
) {
  if (distance == null || samples.length < 2) return null;
  final target = distance.clamp(extents.minDist, extents.maxDist);
  for (var i = 1; i < samples.length; i++) {
    final left = samples[i - 1];
    final right = samples[i];
    if (target <= right.distanceM || i == samples.length - 1) {
      final span = right.distanceM - left.distanceM;
      final t = span <= 0
          ? 0.0
          : ((target - left.distanceM) / span).clamp(0.0, 1.0);
      return ElevationSample(
        distanceM: target,
        elevationM: left.elevationM + (right.elevationM - left.elevationM) * t,
      );
    }
  }
  return samples.last;
}

List<ElevationSample> waypointMarksOnProfile({
  required List<RouteWaypoint> waypoints,
  required List<List<double>> coordinates,
  required List<ElevationSample> profile,
}) {
  if (waypoints.isEmpty || coordinates.length < 2 || profile.length < 2) {
    return const [];
  }
  final along = <double>[0];
  var total = 0.0;
  for (var i = 1; i < coordinates.length; i++) {
    total += haversineMeters(
      RouteWaypoint(lat: coordinates[i - 1][1], lng: coordinates[i - 1][0]),
      RouteWaypoint(lat: coordinates[i][1], lng: coordinates[i][0]),
    );
    along.add(total);
  }
  final extents = _Extents.from(profile);
  if (total <= 0) {
    return [for (final _ in waypoints) profile.first];
  }
  return [
    for (final waypoint in waypoints)
      _markForWaypoint(
        waypoint: waypoint,
        coordinates: coordinates,
        along: along,
        total: total,
        profile: profile,
        extents: extents,
      ),
  ];
}

ElevationSample _markForWaypoint({
  required RouteWaypoint waypoint,
  required List<List<double>> coordinates,
  required List<double> along,
  required double total,
  required List<ElevationSample> profile,
  required _Extents extents,
}) {
  var bestIndex = 0;
  var best = double.infinity;
  for (var i = 0; i < coordinates.length; i++) {
    final distance = haversineMeters(
      waypoint,
      RouteWaypoint(lat: coordinates[i][1], lng: coordinates[i][0]),
    );
    if (distance < best) {
      best = distance;
      bestIndex = i;
    }
  }
  final dist = extents.minDist + (along[bestIndex] / total) * extents.spanDist;
  return _sampleAtDistance(profile, extents, dist) ?? profile.first;
}

/// Elevation ticks. The axis never drops below sea level.
List<double> elevationYTicks(double minEle, double maxEle) {
  final min = math.max(0.0, minEle);
  final max = math.max(min, maxEle);
  final ticks = [
    for (final tick in niceAxisTicks(min, max))
      if (tick >= 0) tick,
  ];
  if (ticks.isEmpty || ticks.last <= ticks.first) return const [0, 1];
  return ticks;
}

/// Distance ticks that start and end on the series itself.
///
/// Nice steps stay inside the ride. The last tick is the ride's own distance,
/// so the axis is not rounded past the end or left short of it.
List<double> distanceAxisTicks(double minDist, double maxDist) {
  if (maxDist < minDist) {
    final swap = minDist;
    minDist = maxDist;
    maxDist = swap;
  }
  if ((maxDist - minDist).abs() < 1e-3) return [minDist];
  final interior = [
    for (final tick in niceAxisTicks(minDist, maxDist))
      if (tick > minDist + 1e-3 && tick < maxDist - 1e-3) tick,
  ];
  return [minDist, ...interior, maxDist];
}

/// Indexes to draw, walking from the right so the final label always wins.
List<int> visibleAxisLabelIndexes(
  List<({double left, double right})> boxes, {
  double gap = 8,
}) {
  if (boxes.isEmpty) return const [];
  final kept = <int>[boxes.length - 1];
  for (var i = boxes.length - 2; i >= 0; i--) {
    final neighbor = boxes[kept.last];
    if (boxes[i].right + gap > neighbor.left) continue;
    kept.add(i);
  }
  return kept.reversed.toList();
}

/// Evenly spaced 1/2/5 ticks covering [[min], [max]].
List<double> niceAxisTicks(double min, double max, {int maxCount = 6}) {
  if (!min.isFinite || !max.isFinite) return const [0, 1];
  if (max < min) {
    final swap = min;
    min = max;
    max = swap;
  }
  final span = max - min;
  if (span <= 0) {
    final step = _niceStep(min.abs() < 1 ? 1 : min.abs(), 1);
    return [min, min + step];
  }
  final step = _niceStep(span, math.max(2, maxCount - 1));
  var start = (min / step).floor() * step;
  var end = (max / step).ceil() * step;
  if (end <= start) end = start + step;
  final ticks = <double>[];
  final lastIndex = ((end - start) / step).round();
  for (var i = 0; i <= lastIndex; i++) {
    ticks.add(_pretty(start + step * i));
  }
  if (ticks.length > maxCount + 2 && maxCount > 3) {
    return niceAxisTicks(min, max, maxCount: maxCount - 1);
  }
  return ticks;
}

double _niceStep(double span, int divisions) {
  final rough = span / divisions;
  if (rough <= 0) return 1;
  final mag = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final residual = rough / mag;
  if (residual <= 1) return mag;
  if (residual <= 2) return 2 * mag;
  if (residual <= 5) return 5 * mag;
  return 10 * mag;
}

double _pretty(double value) {
  if (value.abs() < 1e-9) return 0;
  return double.parse(value.toStringAsFixed(6));
}

String formatElevationM(double meters) => '${meters.round()} m';

String formatSpeedKmh(double kmh) => '${kmh.round()} km/h';

String formatDistanceM(double meters) {
  if (meters >= 10000) return '${(meters / 1000).round()} km';
  if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
  return '${meters.round()} m';
}

void paintDistanceAxisLabels({
  required Canvas canvas,
  required Size plot,
  required List<double> ticks,
  required double minDist,
  required double spanDist,
  required Color color,
}) {
  if (ticks.isEmpty || spanDist <= 0) return;
  const left = ElevationProfileChart.leftAxis;
  final style = TextStyle(
    color: color,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );
  final boxes = <({double left, double right, TextPainter painter})>[];
  for (var i = 0; i < ticks.length; i++) {
    final painter = TextPainter(
      text: TextSpan(
        text: formatDistanceTick(ticks[i], spanDist),
        style: style,
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final x = left + plot.width * ((ticks[i] - minDist) / spanDist);
    final dx = i == 0
        ? x
        : i == ticks.length - 1
        ? x - painter.width
        : x - painter.width / 2;
    boxes.add((left: dx, right: dx + painter.width, painter: painter));
  }
  for (final index in visibleAxisLabelIndexes([
    for (final box in boxes) (left: box.left, right: box.right),
  ])) {
    boxes[index].painter.paint(
      canvas,
      Offset(boxes[index].left, plot.height + 4),
    );
  }
}

String formatDistanceTick(double meters, double spanM) {
  if (spanM >= 1000) {
    final km = meters / 1000;
    if (km.abs() < 0.05) return '0';
    if (km.abs() >= 10) return '${km.round()} km';
    if ((km * 10).round() % 10 == 0) return '${km.round()} km';
    return '${km.toStringAsFixed(1)} km';
  }
  return '${meters.round()} m';
}

/// Live km · elevation chip used on the elevation plot and the map cursor.
class RouteCursorReadout extends StatelessWidget {
  const RouteCursorReadout({
    super.key,
    required this.distanceM,
    this.elevationM,
    this.valueLabel,
    this.heartRateBpm,
    this.powerW,
    this.speedKmh,
    this.extras,
    this.foreground,
    this.background,
  });

  static const width = 168.0;
  static const height = 22.0;

  final double distanceM;
  final double? elevationM;
  final String? valueLabel;
  final double? heartRateBpm;
  final double? powerW;
  final double? speedKmh;
  final String? extras;
  final Color? foreground;
  final Color? background;

  String get label => RouteCursorReadout.text(
    distanceM: distanceM,
    elevationM: elevationM,
    valueLabel: valueLabel,
    heartRateBpm: heartRateBpm,
    powerW: powerW,
    speedKmh: speedKmh,
    extras: extras,
  );

  static String text({
    required double distanceM,
    double? elevationM,
    String? valueLabel,
    double? heartRateBpm,
    double? powerW,
    double? speedKmh,
    String? extras,
  }) {
    final parts = <String>[formatDistanceM(distanceM)];
    if (valueLabel != null && valueLabel.isNotEmpty) {
      parts.add(valueLabel);
    } else if (elevationM != null) {
      parts.add(formatElevationM(elevationM));
    }
    if (speedKmh != null) parts.add(formatSpeedKmh(speedKmh));
    if (heartRateBpm != null) parts.add('${heartRateBpm.round()} bpm');
    if (powerW != null) parts.add('${powerW.round()} W');
    if (extras != null && extras.isNotEmpty) parts.add(extras);
    return parts.join('  ·  ');
  }

  /// Width used to keep the chip on the plot. The chip itself sizes to its text.
  static double layoutWidth(String label) {
    return (label.length * 6.6 + 20).clamp(96.0, 360.0);
  }

  static List<Widget> onMap({
    required RouteCursor? cursor,
    required double? centerLng,
    required double? centerLat,
    required double? zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    if (cursor == null ||
        centerLng == null ||
        centerLat == null ||
        zoom == null) {
      return const [];
    }
    final screen = StoryMapTwoFingerCamera.lngLatToScreen(
      lng: cursor.lng,
      lat: cursor.lat,
      centerLng: centerLng,
      centerLat: centerLat,
      zoom: zoom,
      width: width,
      height: height,
      padLeft: padLeft,
      padTop: padTop,
      padRight: padRight,
      padBottom: padBottom,
    );
    return atScreen(
      cursor: cursor,
      screen: screen,
      width: width,
      height: height,
    );
  }

  static List<Widget> atScreen({
    required RouteCursor cursor,
    required Offset screen,
    required double width,
    required double height,
  }) {
    final label = RouteCursorReadout.text(
      distanceM: cursor.distanceM,
      elevationM: cursor.elevationM,
    );
    final labelWidth = RouteCursorReadout.layoutWidth(label);
    final maxLeft = (width - labelWidth - 8).clamp(8.0, double.infinity);
    final left = (screen.dx - labelWidth / 2).clamp(8.0, maxLeft);
    var top = screen.dy - RouteCursorReadout.height - 14;
    if (top < 8) top = screen.dy + 12;
    if (top + RouteCursorReadout.height > height - 8) {
      top = (height - RouteCursorReadout.height - 8).clamp(8.0, height);
    }
    return [
      Positioned(
        left: left,
        top: top,
        child: RouteCursorReadout(
          distanceM: cursor.distanceM,
          elevationM: cursor.elevationM,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill =
        background ??
        (isDark ? const Color(0xFF1E1E1E) : Colors.white).withValues(
          alpha: 0.94,
        );
    final text = foreground ?? Theme.of(context).colorScheme.onSurface;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            label,
            style: TextStyle(
              color: text,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _WaypointIndexMark extends StatelessWidget {
  const _WaypointIndexMark({
    required this.index,
    required this.role,
    required this.offset,
    required this.fill,
    required this.ring,
    this.selected = false,
  });

  static const double size = 18;
  static const double quietSize = 8;

  final int index;
  final String role;
  final Offset offset;
  final Color fill;
  final Color ring;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final icon = switch (role) {
      'start' => Icons.flag_rounded,
      'finish' => Icons.sports_score_rounded,
      _ => null,
    };
    final mark = selected ? size : quietSize;
    return Positioned(
      left: offset.dx - size / 2,
      top: offset.dy - size / 2,
      width: size,
      height: size,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? fill : WaypointMapStyle.quietFill,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? ring : const Color(0xFFF7F7F7),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: SizedBox(
              width: mark,
              height: mark,
              child: selected
                  ? Center(
                      child: icon != null
                          ? Icon(
                              icon,
                              size: 12,
                              color: RideLineStyle.borderColor,
                            )
                          : Text(
                              '$index',
                              style: TextStyle(
                                color: RideLineStyle.borderColor,
                                fontSize: index >= 10 ? 8 : 10,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _ElevationPainter extends CustomPainter {
  const _ElevationPainter({
    required this.samples,
    required this.extents,
    required this.style,
    required this.lineColor,
    this.cursor,
  });

  final List<ElevationSample> samples;
  final _Extents extents;
  final DetailChartStyle style;
  final Color lineColor;
  final ElevationSample? cursor;

  Offset _point(Size plot, ElevationSample sample) {
    final x =
        plot.width * ((sample.distanceM - extents.minDist) / extents.spanDist);
    final y =
        plot.height *
        (1 - ((sample.elevationM - extents.lo) / (extents.hi - extents.lo)));
    return Offset(x.clamp(0, plot.width), y.clamp(0, plot.height));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = ElevationProfileChart.leftAxis;
    const bottom = ElevationProfileChart.bottomAxis;
    final plot = Size(
      (size.width - left).clamp(1, size.width),
      (size.height - bottom).clamp(1, size.height),
    );

    canvas.save();
    canvas.translate(left, 0);
    _paintGrid(canvas, plot);
    _paintProfile(canvas, plot);
    if (cursor != null) _paintCursor(canvas, plot, cursor!);
    canvas.restore();

    _paintYLabels(canvas, plot);
    _paintXLabels(canvas, plot);
  }

  void _paintGrid(Canvas canvas, Size plot) {
    final paint = Paint()
      ..color = style.grid
      ..strokeWidth = 1;
    for (final tick in extents.yTicks) {
      final y = _yFor(plot, tick);
      canvas.drawLine(Offset(0, y), Offset(plot.width, y), paint);
    }
    final vPaint = Paint()
      ..color = style.gridSoft
      ..strokeWidth = 1;
    for (final tick in extents.xTicks) {
      final x = _xFor(plot, tick);
      canvas.drawLine(Offset(x, 0), Offset(x, plot.height), vPaint);
    }
  }

  void _paintProfile(Canvas canvas, Size plot) {
    if (samples.length < 2) return;
    final path = _pathFor(plot, samples);
    final fill = Path.from(path)
      ..lineTo(_point(plot, samples.last).dx, plot.height)
      ..lineTo(_point(plot, samples.first).dx, plot.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.22),
            lineColor.withValues(alpha: 0.04),
          ],
        ).createShader(Rect.fromLTWH(0, 0, plot.width, plot.height)),
    );
    _stroke(canvas, path, lineColor);
  }

  Path _pathFor(Size plot, List<ElevationSample> run) {
    final path = Path();
    for (var i = 0; i < run.length; i++) {
      final point = _point(plot, run[i]);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path;
  }

  void _stroke(Canvas canvas, Path path, Color color) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  void _paintCursor(Canvas canvas, Size plot, ElevationSample cursor) {
    final point = _point(plot, cursor);
    canvas.drawLine(
      Offset(point.dx, 0),
      Offset(point.dx, plot.height),
      Paint()
        ..color = lineColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(point, 5, Paint()..color = style.markerFill);
    canvas.drawCircle(point, 4, Paint()..color = lineColor);
  }

  void _paintYLabels(Canvas canvas, Size plot) {
    for (final tick in extents.yTicks) {
      final y = _yFor(plot, tick);
      _drawLabel(
        canvas,
        formatElevationM(tick),
        Offset(0, y - 6),
        width: ElevationProfileChart.leftAxis - 6,
        align: TextAlign.right,
      );
    }
  }

  void _paintXLabels(Canvas canvas, Size plot) {
    paintDistanceAxisLabels(
      canvas: canvas,
      plot: plot,
      ticks: extents.xTicks,
      minDist: extents.minDist,
      spanDist: extents.spanDist,
      color: style.axis,
    );
  }

  double _xFor(Size plot, double distance) {
    return plot.width * ((distance - extents.minDist) / extents.spanDist);
  }

  double _yFor(Size plot, double elevation) {
    return plot.height *
        (1 - ((elevation - extents.lo) / (extents.hi - extents.lo)));
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset offset, {
    required double width,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: style.axis,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: width);
    final dx = align == TextAlign.right
        ? offset.dx + width - painter.width
        : align == TextAlign.center
        ? offset.dx + (width - painter.width) / 2
        : offset.dx;
    painter.paint(canvas, Offset(dx, offset.dy));
  }

  @override
  bool shouldRepaint(covariant _ElevationPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.style != style ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.cursor?.distanceM != cursor?.distanceM ||
        oldDelegate.cursor?.elevationM != cursor?.elevationM;
  }
}
