import 'package:flutter/material.dart';

import '../../shared/widgets/detail_screen_style.dart';
import 'elevation_profile_chart.dart';

/// Axis ranges and ticks of a value plotted along distance.
class ProfileExtents {
  const ProfileExtents({
    required this.minDist,
    required this.maxDist,
    required this.lo,
    required this.hi,
    required this.yTicks,
    required this.xTicks,
  });

  final double minDist;
  final double maxDist;
  final double lo;
  final double hi;
  final List<double> yTicks;
  final List<double> xTicks;

  double get spanDist => maxDist - minDist <= 0 ? 1.0 : maxDist - minDist;

  /// [yTicksFor] picks the value ticks from the value range.
  static ProfileExtents from<T>(
    List<T> samples, {
    required double Function(T) distanceOf,
    required double Function(T) valueOf,
    required List<double> Function(double min, double max) yTicksFor,
  }) {
    var minVal = valueOf(samples.first);
    var maxVal = minVal;
    var minDist = distanceOf(samples.first);
    var maxDist = minDist;
    for (final sample in samples) {
      final value = valueOf(sample);
      final distance = distanceOf(sample);
      if (value < minVal) minVal = value;
      if (value > maxVal) maxVal = value;
      if (distance < minDist) minDist = distance;
      if (distance > maxDist) maxDist = distance;
    }
    final yTicks = yTicksFor(minVal, maxVal);
    final lo = yTicks.first;
    final hi = yTicks.last <= lo ? lo + 1 : yTicks.last;
    return ProfileExtents(
      minDist: minDist,
      maxDist: maxDist,
      lo: lo,
      hi: hi,
      yTicks: yTicks,
      xTicks: distanceAxisTicks(minDist, maxDist),
    );
  }
}

/// Paints a value along distance: grid, filled line, cursor and axis labels.
class DistanceProfilePainter<T> extends CustomPainter {
  const DistanceProfilePainter({
    required this.samples,
    required this.distanceOf,
    required this.valueOf,
    required this.formatTick,
    required this.extents,
    required this.style,
    required this.lineColor,
    this.cursor,
  });

  final List<T> samples;
  final double Function(T) distanceOf;
  final double Function(T) valueOf;
  final String Function(double value) formatTick;
  final ProfileExtents extents;
  final DetailChartStyle style;
  final Color lineColor;
  final T? cursor;

  Offset _point(Size plot, T sample) {
    return Offset(
      _xFor(plot, distanceOf(sample)).clamp(0, plot.width),
      _yFor(plot, valueOf(sample)).clamp(0, plot.height),
    );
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
    final c = cursor;
    if (c != null) _paintCursor(canvas, plot, c);
    canvas.restore();

    _paintYLabels(canvas, plot);
    paintDistanceAxisLabels(
      canvas: canvas,
      plot: plot,
      ticks: extents.xTicks,
      minDist: extents.minDist,
      spanDist: extents.spanDist,
      color: style.axis,
    );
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
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final point = _point(plot, samples[i]);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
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
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  void _paintCursor(Canvas canvas, Size plot, T cursor) {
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
    const width = ElevationProfileChart.leftAxis - 6;
    for (final tick in extents.yTicks) {
      final painter = TextPainter(
        text: TextSpan(
          text: formatTick(tick),
          style: TextStyle(
            color: style.axis,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textAlign: TextAlign.right,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: width);
      painter.paint(canvas, Offset(width - painter.width, _yFor(plot, tick) - 6));
    }
  }

  double _xFor(Size plot, double distance) {
    return plot.width * ((distance - extents.minDist) / extents.spanDist);
  }

  double _yFor(Size plot, double value) {
    return plot.height *
        (1 - ((value - extents.lo) / (extents.hi - extents.lo)));
  }

  @override
  bool shouldRepaint(covariant DistanceProfilePainter<T> oldDelegate) {
    final old = oldDelegate.cursor;
    final now = cursor;
    return oldDelegate.samples != samples ||
        oldDelegate.style != style ||
        oldDelegate.lineColor != lineColor ||
        (old == null) != (now == null) ||
        (old != null &&
            now != null &&
            (distanceOf(old) != distanceOf(now) ||
                valueOf(old) != valueOf(now)));
  }
}
