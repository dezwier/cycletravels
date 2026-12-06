import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import 'distance_profile_painter.dart';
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
    final extents = ProfileExtents.from(
      samples,
      distanceOf: _distance,
      valueOf: _value,
      yTicksFor: niceAxisTicks,
    );
    final selected = _sampleAt(
      samples,
      extents,
      widget.cursorDistanceM ?? _cursorDist,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final plotSize = Size(constraints.maxWidth, constraints.maxHeight);
        final lineColor = widget.lineColor ?? style.accent;
        final plot = Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              key: _plotKey,
              painter: DistanceProfilePainter<SensorSample>(
                samples: samples,
                distanceOf: _distance,
                valueOf: _value,
                extents: extents,
                cursor: selected,
                style: style,
                lineColor: lineColor,
                formatTick: widget.formatTick ?? widget.formatValue,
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
    ProfileExtents extents,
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

  void _setFromGlobal(Offset global, ProfileExtents extents) {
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

SensorSample? _sampleAt(
  List<SensorSample> samples,
  ProfileExtents extents,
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

double _distance(SensorSample s) => s.distanceM;
double _value(SensorSample s) => s.value;
