import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_theme.dart';

class ElevationProfileChart extends StatefulWidget {
  const ElevationProfileChart({
    super.key,
    required this.samples,
    this.loading = false,
  });

  static const double height = 148;
  static const double leftAxis = 40;
  static const double bottomAxis = 18;

  final List<ElevationSample> samples;
  final bool loading;

  @override
  State<ElevationProfileChart> createState() => _ElevationProfileChartState();
}

class _ElevationProfileChartState extends State<ElevationProfileChart> {
  double? _cursorDist;

  @override
  void didUpdateWidget(covariant ElevationProfileChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.samples, widget.samples)) {
      _cursorDist = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: ElevationProfileChart.height,
      width: double.infinity,
      child: widget.loading
          ? const PulsePlaceholder.image(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            )
          : widget.samples.length < 2
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: MapChromeTheme.parchmentEdge.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Text(
                  'Elevation profile appears after a route is drawn',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: MapChromeTheme.labelMuted,
                    fontSize: 12,
                  ),
                ),
              ),
            )
          : _chart(),
    );
  }

  Widget _chart() {
    final samples = widget.samples;
    final extents = _Extents.from(samples);
    final selected = _sampleAt(samples, extents, _cursorDist);
    return Column(
      children: [
        SizedBox(
          height: 18,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              selected == null
                  ? 'Tap the profile'
                  : '${formatDistanceM(selected.distanceM)}  ·  ${formatElevationM(selected.elevationM)}',
              style: const TextStyle(
                color: MapChromeTheme.leather,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: ElevationProfileChart.leftAxis,
                child: Padding(
                  padding: const EdgeInsets.only(
                    bottom: ElevationProfileChart.bottomAxis,
                    right: 4,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatElevationM(extents.maxEle),
                        style: _axisStyle,
                      ),
                      Text(
                        formatElevationM(extents.minEle),
                        style: _axisStyle,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final plot = Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (details) =>
                                _setCursor(details.localPosition, plot, extents),
                            onPanStart: (details) =>
                                _setCursor(details.localPosition, plot, extents),
                            onPanUpdate: (details) =>
                                _setCursor(details.localPosition, plot, extents),
                            child: CustomPaint(
                              key: const ValueKey('elevation-profile-plot'),
                              painter: _ElevationPainter(
                                samples: samples,
                                extents: extents,
                                cursor: selected,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(
                      height: ElevationProfileChart.bottomAxis,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(formatDistanceM(extents.minDist), style: _axisStyle),
                          Text(formatDistanceM(extents.maxDist), style: _axisStyle),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _setCursor(Offset local, Size plot, _Extents extents) {
    final x = local.dx.clamp(0.0, plot.width);
    final t = plot.width <= 0 ? 0.0 : x / plot.width;
    setState(() => _cursorDist = extents.minDist + t * extents.spanDist);
  }
}

const _axisStyle = TextStyle(
  color: MapChromeTheme.labelMuted,
  fontSize: 10,
  fontWeight: FontWeight.w600,
);

class _Extents {
  const _Extents({
    required this.minEle,
    required this.maxEle,
    required this.minDist,
    required this.maxDist,
  });

  final double minEle;
  final double maxEle;
  final double minDist;
  final double maxDist;

  double get spanEle {
    final span = maxEle - minEle;
    return span.abs() < 8 ? 8.0 : span;
  }

  double get spanDist => maxDist - minDist <= 0 ? 1.0 : maxDist - minDist;

  double get lo => minEle - spanEle * 0.12;
  double get hi => maxEle + spanEle * 0.12;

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
    return _Extents(
      minEle: minEle,
      maxEle: maxEle,
      minDist: minDist,
      maxDist: maxDist,
    );
  }
}

ElevationSample? _sampleAt(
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

String formatElevationM(double meters) => '${meters.round()} m';

String formatDistanceM(double meters) {
  if (meters >= 10000) return '${(meters / 1000).round()} km';
  if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
  return '${meters.round()} m';
}

class _ElevationPainter extends CustomPainter {
  const _ElevationPainter({
    required this.samples,
    required this.extents,
    this.cursor,
  });

  final List<ElevationSample> samples;
  final _Extents extents;
  final ElevationSample? cursor;

  Offset _point(Size size, ElevationSample sample) {
    final x = size.width * ((sample.distanceM - extents.minDist) / extents.spanDist);
    final y = size.height *
        (1 - ((sample.elevationM - extents.lo) / (extents.hi - extents.lo)));
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final point = _point(size, samples[i]);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = MapChromeTheme.leather.withValues(alpha: 0.16),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = MapChromeTheme.leather
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    if (cursor != null) {
      final point = _point(size, cursor!);
      canvas.drawLine(
        Offset(point.dx, 0),
        Offset(point.dx, size.height),
        Paint()
          ..color = MapChromeTheme.leather.withValues(alpha: 0.45)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(point, 4, Paint()..color = MapChromeTheme.leather);
    }
  }

  @override
  bool shouldRepaint(covariant _ElevationPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.cursor?.distanceM != cursor?.distanceM ||
        oldDelegate.cursor?.elevationM != cursor?.elevationM;
  }
}
