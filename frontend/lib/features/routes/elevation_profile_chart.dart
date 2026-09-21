import 'package:flutter/material.dart';

import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_theme.dart';
import '../../shared/services/route_builder_api_service.dart';

class ElevationProfileChart extends StatelessWidget {
  const ElevationProfileChart({
    super.key,
    required this.samples,
    this.loading = false,
  });

  static const double height = 88;

  final List<ElevationSample> samples;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: loading
          ? const PulsePlaceholder.image(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            )
          : samples.length < 2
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
          : CustomPaint(
              painter: _ElevationPainter(samples),
              child: const SizedBox.expand(),
            ),
    );
  }
}

class _ElevationPainter extends CustomPainter {
  const _ElevationPainter(this.samples);

  final List<ElevationSample> samples;

  @override
  void paint(Canvas canvas, Size size) {
    var minEle = samples.first.elevationM;
    var maxEle = minEle;
    var maxDist = samples.last.distanceM;
    for (final sample in samples) {
      if (sample.elevationM < minEle) minEle = sample.elevationM;
      if (sample.elevationM > maxEle) maxEle = sample.elevationM;
      if (sample.distanceM > maxDist) maxDist = sample.distanceM;
    }
    final span = (maxEle - minEle).abs() < 8 ? 8.0 : maxEle - minEle;
    final pad = span * 0.12;
    final lo = minEle - pad;
    final hi = maxEle + pad;
    final dx = maxDist <= 0 ? 1.0 : maxDist;
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final sample = samples[i];
      final x = size.width * (sample.distanceM / dx);
      final y = size.height * (1 - ((sample.elevationM - lo) / (hi - lo)));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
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
  }

  @override
  bool shouldRepaint(covariant _ElevationPainter oldDelegate) {
    return oldDelegate.samples != samples;
  }
}
