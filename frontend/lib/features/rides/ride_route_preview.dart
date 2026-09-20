import 'package:flutter/material.dart';

import '../map/ride_line_style.dart';
import '../stories/story_route_color_picker.dart';

/// Bare polyline sketch for ride list rows — no map tiles.
class RideRoutePreview extends StatelessWidget {
  const RideRoutePreview({
    super.key,
    required this.points,
    this.colorHex,
  });

  final List<List<double>> points;
  final String? colorHex;

  static const double width = 76;
  static const double height = 52;

  @override
  Widget build(BuildContext context) {
    final color = (colorHex != null && colorHex!.trim().isNotEmpty)
        ? colorFromHex(colorHex!.trim())
        : RideLineStyle.defaultColor;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _RideRoutePainter(points: points, color: color),
      ),
    );
  }
}

class _RideRoutePainter extends CustomPainter {
  const _RideRoutePainter({
    required this.points,
    required this.color,
  });

  final List<List<double>> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    var minLng = points.first[0];
    var maxLng = minLng;
    var minLat = points.first[1];
    var maxLat = minLat;
    for (final point in points) {
      final lng = point[0];
      final lat = point[1];
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
    }

    const pad = 5.0;
    final inner = Size(size.width - pad * 2, size.height - pad * 2);
    if (inner.width <= 0 || inner.height <= 0) return;

    final spanLng = (maxLng - minLng).abs();
    final spanLat = (maxLat - minLat).abs();
    final scaleX = spanLng < 1e-9 ? 0.0 : inner.width / spanLng;
    final scaleY = spanLat < 1e-9 ? 0.0 : inner.height / spanLat;
    final scale = scaleX == 0
        ? scaleY
        : scaleY == 0
            ? scaleX
            : (scaleX < scaleY ? scaleX : scaleY);
    if (scale <= 0) return;

    final drawnWidth = spanLng * scale;
    final drawnHeight = spanLat * scale;
    final originX = pad + (inner.width - drawnWidth) / 2;
    final originY = pad + (inner.height - drawnHeight) / 2;

    Offset toOffset(List<double> point) {
      final dx = originX + (point[0] - minLng) * scale;
      final dy = originY + (maxLat - point[1]) * scale;
      return Offset(dx, dy);
    }

    final path = Path()..moveTo(toOffset(points.first).dx, toOffset(points.first).dy);
    for (var i = 1; i < points.length; i++) {
      final offset = toOffset(points[i]);
      path.lineTo(offset.dx, offset.dy);
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _RideRoutePainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.points != points;
  }
}
