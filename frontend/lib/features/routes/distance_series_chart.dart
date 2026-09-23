import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import 'elevation_profile_chart.dart';

class DistanceSeriesChart extends StatefulWidget {
  const DistanceSeriesChart({
    super.key,
    required this.samples,
    required this.formatValue,
    this.formatTick,
    required this.seriesTitle,
    this.loading = false,
    this.style = DetailChartStyle.parchment,
    this.lineColor,
    this.cursorDistanceM,
    this.onCursor,
    this.onInteracting,
    this.heartRateBpm,
    this.powerW,
    this.speedKmh,
    this.readoutExtras,
  });

  static const double height = ElevationProfileChart.height;

  final List<SensorSample> samples;
  final String Function(double value) formatValue;
  final String Function(double value)? formatTick;
  final String seriesTitle;
  final bool loading;
  final DetailChartStyle style;
  final Color? lineColor;
  final double? cursorDistanceM;
  final ValueChanged<double>? onCursor;
  final ValueChanged<bool>? onInteracting;
  final double? heartRateBpm;
  final double? powerW;
  final double? speedKmh;
  final String? Function(SensorSample selected)? readoutExtras;

  @override
  State<DistanceSeriesChart> createState() => _DistanceSeriesChartState();
}

class _DistanceSeriesChartState extends State<DistanceSeriesChart> {
  double? _cursorDist;
  final GlobalKey _plotKey = GlobalKey();

  @override
  void didUpdateWidget(covariant DistanceSeriesChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.samples, widget.samples)) {
      _cursorDist = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return SizedBox(
      height: DistanceSeriesChart.height,
      width: double.infinity,
      child: widget.loading
          ? const PulsePlaceholder.image(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            )
          : widget.samples.length < 2
          ? const SizedBox.shrink()
          : _chart(style),
    );
  }

  Widget _chart(DetailChartStyle style) {
    final samples = widget.samples;
    final extents = _SeriesExtents.from(samples);
    final selected = _sampleAt(samples, extents, widget.cursorDistanceM ?? _cursorDist);
    return LayoutBuilder(
      builder: (context, constraints) {
        final plotSize = Size(constraints.maxWidth, constraints.maxHeight);
        final lineColor = widget.lineColor ?? style.accent;
        final plot = Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              key: _plotKey,
              painter: _SeriesPainter(
                samples: samples,
                extents: extents,
                cursor: selected,
                style: style,
                lineColor: lineColor,
                formatValue: widget.formatTick ?? widget.formatValue,
              ),
              child: const SizedBox.expand(),
            ),
            if (selected != null)
              _cursorReadout(selected, extents, plotSize, style),
          ],
        );
        return RawGestureDetector(
          key: ValueKey('${widget.seriesTitle}-plot'),
          behavior: HitTestBehavior.opaque,
          gestures: {
            HorizontalDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  HorizontalDragGestureRecognizer
                >(() => HorizontalDragGestureRecognizer(), (instance) {
                  instance.onDown = (details) {
                    _setFromGlobal(details.globalPosition, extents);
                  };
                  instance.onStart = (details) {
                    widget.onInteracting?.call(true);
                    _setFromGlobal(details.globalPosition, extents);
                  };
                  instance.onUpdate = (details) {
                    _setFromGlobal(details.globalPosition, extents);
                  };
                  instance.onEnd = (_) => widget.onInteracting?.call(false);
                  instance.onCancel = () => widget.onInteracting?.call(false);
                }),
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  () => TapGestureRecognizer(),
                  (instance) {
                    instance.onTapDown = (details) =>
                        _setFromGlobal(details.globalPosition, extents);
                  },
                ),
          },
          child: plot,
        );
      },
    );
  }

  Widget _cursorReadout(
    SensorSample selected,
    _SeriesExtents extents,
    Size size,
    DetailChartStyle style,
  ) {
    const left = ElevationProfileChart.leftAxis;
    const bottom = ElevationProfileChart.bottomAxis;
    final label = RouteCursorReadout.text(
      distanceM: selected.distanceM,
      valueLabel: widget.formatValue(selected.value),
      extras: widget.readoutExtras?.call(selected),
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
        (1 - ((selected.value - extents.lo) / (extents.hi - extents.lo))).clamp(
          0.0,
          1.0,
        );
    final rightLimit = size.width - labelWidth < left
        ? left
        : size.width - labelWidth;
    var leftPos = (dx - labelWidth / 2).clamp(left, rightLimit);
    var topPos = dy - labelHeight - 8;
    if (topPos < 0) topPos = dy + 10;
    return Positioned(
      left: leftPos,
      top: topPos,
      child: RouteCursorReadout(
        distanceM: selected.distanceM,
        valueLabel: widget.formatValue(selected.value),
        extras: widget.readoutExtras?.call(selected),
        heartRateBpm: widget.heartRateBpm,
        powerW: widget.powerW,
        speedKmh: widget.speedKmh,
        foreground: style.title,
        background: style.markerFill.withValues(alpha: 0.94),
      ),
    );
  }

  void _setFromGlobal(Offset global, _SeriesExtents extents) {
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

class _SeriesExtents {
  const _SeriesExtents({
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

  static _SeriesExtents from(List<SensorSample> samples) {
    var minVal = samples.first.value;
    var maxVal = minVal;
    var minDist = samples.first.distanceM;
    var maxDist = minDist;
    for (final sample in samples) {
      if (sample.value < minVal) minVal = sample.value;
      if (sample.value > maxVal) maxVal = sample.value;
      if (sample.distanceM < minDist) minDist = sample.distanceM;
      if (sample.distanceM > maxDist) maxDist = sample.distanceM;
    }
    final yTicks = niceAxisTicks(minVal, maxVal);
    final xTicks = niceAxisTicks(minDist, maxDist);
    final lo = yTicks.first;
    final hi = yTicks.last <= lo ? lo + 1 : yTicks.last;
    return _SeriesExtents(
      minDist: minDist,
      maxDist: maxDist,
      lo: lo,
      hi: hi,
      yTicks: yTicks,
      xTicks: xTicks,
    );
  }
}

SensorSample? _sampleAt(
  List<SensorSample> samples,
  _SeriesExtents extents,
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
      return SensorSample(
        distanceM: target,
        value: left.value + (right.value - left.value) * t,
      );
    }
  }
  return samples.last;
}

class _SeriesPainter extends CustomPainter {
  const _SeriesPainter({
    required this.samples,
    required this.extents,
    required this.style,
    required this.lineColor,
    required this.formatValue,
    this.cursor,
  });

  final List<SensorSample> samples;
  final _SeriesExtents extents;
  final DetailChartStyle style;
  final Color lineColor;
  final String Function(double value) formatValue;
  final SensorSample? cursor;

  Offset _point(Size plot, SensorSample sample) {
    final x =
        plot.width * ((sample.distanceM - extents.minDist) / extents.spanDist);
    final y =
        plot.height *
        (1 - ((sample.value - extents.lo) / (extents.hi - extents.lo)));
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

  void _paintCursor(Canvas canvas, Size plot, SensorSample cursor) {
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
      final painter = TextPainter(
        text: TextSpan(
          text: formatValue(tick),
          style: TextStyle(
            color: style.axis,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textAlign: TextAlign.right,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: ElevationProfileChart.leftAxis - 6);
      painter.paint(
        canvas,
        Offset(ElevationProfileChart.leftAxis - 6 - painter.width, y - 6),
      );
    }
  }

  void _paintXLabels(Canvas canvas, Size plot) {
    final span = extents.spanDist;
    for (var i = 0; i < extents.xTicks.length; i++) {
      final tick = extents.xTicks[i];
      final x = ElevationProfileChart.leftAxis + _xFor(plot, tick);
      final align = i == 0
          ? TextAlign.left
          : i == extents.xTicks.length - 1
          ? TextAlign.right
          : TextAlign.center;
      const width = 52.0;
      final left = align == TextAlign.left
          ? x
          : align == TextAlign.right
          ? x - width
          : x - width / 2;
      final painter = TextPainter(
        text: TextSpan(
          text: formatDistanceTick(tick, span),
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
      painter.paint(
        canvas,
        Offset(
          left.clamp(ElevationProfileChart.leftAxis, plot.width),
          plot.height + 4,
        ),
      );
    }
  }

  double _xFor(Size plot, double distance) {
    return plot.width * ((distance - extents.minDist) / extents.spanDist);
  }

  double _yFor(Size plot, double value) {
    return plot.height * (1 - ((value - extents.lo) / (extents.hi - extents.lo)));
  }

  @override
  bool shouldRepaint(covariant _SeriesPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.cursor?.distanceM != cursor?.distanceM ||
        oldDelegate.cursor?.value != cursor?.value;
  }
}

String formatSpeed(double kmh) => formatSpeedKmh(kmh);

String formatHeartRate(double bpm) => '${bpm.round()} bpm';

String formatPowerW(double watts) => '${watts.round()} W';

double? sensorValueAt(List<SensorSample> profile, double distanceM) {
  if (profile.isEmpty) return null;
  if (profile.length < 2) return profile.first.value;
  final target = distanceM.clamp(
    profile.first.distanceM,
    profile.last.distanceM,
  );
  for (var i = 1; i < profile.length; i++) {
    final left = profile[i - 1];
    final right = profile[i];
    if (target <= right.distanceM || i == profile.length - 1) {
      final span = right.distanceM - left.distanceM;
      final t = span <= 0
          ? 0.0
          : ((target - left.distanceM) / span).clamp(0.0, 1.0);
      return left.value + (right.value - left.value) * t;
    }
  }
  return profile.last.value;
}
