import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/themes/app_theme.dart';
import '../ride_stats.dart';
import 'best_effort_cards.dart';

enum RideEvolutionAxis { length, heartRate, elevation, power, speed }

class RideEvolutionChart extends StatefulWidget {
  const RideEvolutionChart({
    super.key,
    required this.points,
    required this.onOpen,
  });

  final List<EvolutionPoint> points;
  final RideOpener onOpen;

  @override
  State<RideEvolutionChart> createState() => _RideEvolutionChartState();
}

class _RideEvolutionChartState extends State<RideEvolutionChart> {
  RideEvolutionAxis _axis = RideEvolutionAxis.length;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final axisColor = isDark ? Colors.white38 : Colors.black38;
    final gridColor = isDark ? Colors.white12 : const Color(0x11000000);
    final plotted = _plotted();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final axis in RideEvolutionAxis.values) ...[
                if (axis != RideEvolutionAxis.length) const SizedBox(width: 6),
                _AxisChip(
                  label: _axisLabel(axis),
                  selected: axis == _axis,
                  onTap: () => setState(() => _axis = axis),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: plotted.isEmpty
              ? Center(
                  child: Text(
                    widget.points.isEmpty
                        ? 'Ride to see how your rides change'
                        : 'No rides with this metric',
                    textAlign: TextAlign.center,
                  ),
                )
              : _chart(plotted, axisColor, gridColor),
        ),
      ],
    );
  }

  List<_PlotPoint> _plotted() {
    final spots = <_PlotPoint>[];
    for (final point in widget.points) {
      final y = _y(point);
      if (y == null) continue;
      spots.add(_PlotPoint(point, y));
    }
    return spots;
  }

  double? _y(EvolutionPoint point) {
    return switch (_axis) {
      RideEvolutionAxis.length => _metric(
        point.distanceM == null ? null : point.distanceM! / 1000,
      ),
      RideEvolutionAxis.heartRate => _metric(point.avgHr),
      RideEvolutionAxis.elevation => _metric(point.elevationM, allowZero: true),
      RideEvolutionAxis.power => _metric(point.avgPower),
      RideEvolutionAxis.speed => _metric(point.avgKmh),
    };
  }

  Widget _chart(List<_PlotPoint> plotted, Color axisColor, Color gridColor) {
    final xs = plotted
        .map((point) => point.ride.startedAt.millisecondsSinceEpoch.toDouble())
        .toList();
    final ys = plotted.map((point) => point.y).toList();
    final xBounds = _timeBounds(xs.reduce(math.min), xs.reduce(math.max));
    final yBounds = _valueBounds(ys.reduce(math.min), ys.reduce(math.max));
    final spots = [
      for (final point in plotted)
        ScatterSpot(
          point.ride.startedAt.millisecondsSinceEpoch.toDouble(),
          point.y,
          dotPainter: FlDotCirclePainter(
            radius: 3,
            color: AppTheme.darkGreen.withValues(alpha: 0.5),
          ),
        ),
    ];

    return ScatterChart(
      ScatterChartData(
        minX: xBounds.min,
        maxX: xBounds.max,
        minY: yBounds.min,
        maxY: yBounds.max,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yBounds.step,
          getDrawingHorizontalLine: (value) =>
              FlLine(color: gridColor, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        scatterTouchData: ScatterTouchData(
          enabled: true,
          handleBuiltInTouches: false,
          touchSpotThreshold: 16,
          touchCallback: (event, response) {
            if (event is! FlTapUpEvent) return;
            final index = response?.touchedSpot?.spotIndex;
            if (index == null || index < 0 || index >= plotted.length) return;
            final ride = plotted[index].ride;
            widget.onOpen(
              id: ride.id,
              startedAt: ride.startedAt,
              distanceM: ride.distanceM,
              elevationM: ride.elevationM,
            );
          },
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: yBounds.step,
              getTitlesWidget: (value, meta) => _tick(
                value,
                min: yBounds.min,
                max: yBounds.max,
                step: yBounds.step,
                axisColor: axisColor,
                label: _formatY(value),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: xBounds.step,
              getTitlesWidget: (value, meta) => _tick(
                value,
                min: xBounds.min,
                max: xBounds.max,
                step: xBounds.step,
                axisColor: axisColor,
                label: _formatX(value, xBounds.max - xBounds.min),
                top: 6,
              ),
            ),
          ),
        ),
        scatterSpots: spots,
      ),
      duration: Duration.zero,
    );
  }

  Widget _tick(
    double value, {
    required double min,
    required double max,
    required double step,
    required Color axisColor,
    required String label,
    double top = 0,
  }) {
    if ((value - min).abs() < step * 0.2 || (value - max).abs() < step * 0.2) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Text(label, style: TextStyle(fontSize: 10, color: axisColor)),
    );
  }
}

class _PlotPoint {
  const _PlotPoint(this.ride, this.y);

  final EvolutionPoint ride;
  final double y;
}

class _AxisBounds {
  const _AxisBounds(this.min, this.max, this.step);

  final double min;
  final double max;
  final double step;
}

class _AxisChip extends StatelessWidget {
  const _AxisChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = AppTheme.darkGreen;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? color
                : (isDark ? Colors.white10 : const Color(0xFFF2F2F2)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? color
                  : (isDark ? Colors.white24 : const Color(0xFFD0D0D0)),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1,
              color: selected
                  ? Colors.white
                  : (isDark ? Colors.white70 : const Color(0xFF5A5A5A)),
            ),
          ),
        ),
      ),
    );
  }
}

double? _metric(double? value, {bool allowZero = false}) {
  if (value == null) return null;
  if (allowZero) return value < 0 ? null : value;
  return value <= 0 ? null : value;
}

String _axisLabel(RideEvolutionAxis axis) {
  return switch (axis) {
    RideEvolutionAxis.length => 'Length',
    RideEvolutionAxis.heartRate => 'Heart rate',
    RideEvolutionAxis.elevation => 'Elevation',
    RideEvolutionAxis.power => 'Power',
    RideEvolutionAxis.speed => 'Speed',
  };
}

_AxisBounds _timeBounds(double low, double high) {
  const day = 86400000.0;
  if (high - low < day) {
    return _AxisBounds(low - day, high + day, day);
  }
  final pad = (high - low) * 0.04;
  final min = low - pad;
  final max = high + pad;
  return _AxisBounds(min, max, (max - min) / 4);
}

_AxisBounds _valueBounds(double low, double high) {
  if (high <= low) {
    final pad = low == 0 ? 1.0 : low.abs() * 0.2;
    low = math.max(0, low - pad);
    high = high + pad;
  } else {
    final pad = (high - low) * 0.08;
    low = math.max(0, low - pad);
    high = high + pad;
  }
  final step = _niceStep(high - low);
  final min = (low / step).floorToDouble() * step;
  var max = (high / step).ceilToDouble() * step;
  if (max <= min) max = min + step;
  return _AxisBounds(math.max(0, min), max, step);
}

double _niceStep(double span) {
  if (span <= 0 || !span.isFinite) return 1;
  final raw = span / 4;
  final exponent = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final fraction = raw / exponent;
  final nice = fraction <= 1
      ? 1
      : fraction <= 2
      ? 2
      : fraction <= 5
      ? 5
      : 10;
  return nice * exponent;
}

String _formatY(double value) {
  if (value >= 100 || value == value.roundToDouble()) {
    return value.round().toString();
  }
  return value.toStringAsFixed(1);
}

String _formatX(double millis, double spanMs) {
  final date = DateTime.fromMillisecondsSinceEpoch(millis.round());
  if (spanMs > 800 * 86400000) return DateFormat('yyyy').format(date);
  if (spanMs > 120 * 86400000) return DateFormat('MMM yy').format(date);
  return DateFormat('d MMM').format(date);
}
