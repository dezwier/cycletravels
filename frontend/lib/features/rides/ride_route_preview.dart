import 'package:flutter/material.dart';

import '../map/ride_line_style.dart';
import '../stories/story_route_color_picker.dart';

/// Bare polyline sketch for ride list rows and story cards — no map tiles.
class RideRoutePreview extends StatelessWidget {
  const RideRoutePreview({
    super.key,
    this.points = const [],
    this.polylines = const [],
    this.colorHex,
    this.paintWidth,
    this.paintHeight,
  });

  final List<List<double>> points;
  final List<List<List<double>>> polylines;
  final String? colorHex;
  final double? paintWidth;
  final double? paintHeight;

  static const double width = 76;
  static const double height = 52;

  List<List<List<double>>> get resolvedPolylines {
    if (polylines.isNotEmpty) return polylines;
    if (points.length >= 2) return [points];
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final color = (colorHex != null && colorHex!.trim().isNotEmpty)
        ? colorFromHex(colorHex!.trim())
        : RideLineStyle.defaultColor;
    return SizedBox(
      width: paintWidth ?? width,
      height: paintHeight ?? height,
      child: CustomPaint(
        painter: RideRoutePainter(polylines: resolvedPolylines, color: color),
      ),
    );
  }
}

class RideRoutePainter extends CustomPainter {
  const RideRoutePainter({required this.polylines, required this.color});

  final List<List<List<double>>> polylines;
  final Color color;

  static List<Path> pathsFor(List<List<List<double>>> polylines, Size size) {
    final lines = [
      for (final line in polylines)
        if (line.length >= 2) line,
    ];
    if (lines.isEmpty) return const [];

    var minLng = lines.first.first[0];
    var maxLng = minLng;
    var minLat = lines.first.first[1];
    var maxLat = minLat;
    for (final line in lines) {
      for (final point in line) {
        final lng = point[0];
        final lat = point[1];
        if (lng < minLng) minLng = lng;
        if (lng > maxLng) maxLng = lng;
        if (lat < minLat) minLat = lat;
        if (lat > maxLat) maxLat = lat;
      }
    }

    const pad = 5.0;
    final inner = Size(size.width - pad * 2, size.height - pad * 2);
    if (inner.width <= 0 || inner.height <= 0) return const [];

    final spanLng = (maxLng - minLng).abs();
    final spanLat = (maxLat - minLat).abs();
    final scaleX = spanLng < 1e-9 ? 0.0 : inner.width / spanLng;
    final scaleY = spanLat < 1e-9 ? 0.0 : inner.height / spanLat;
    final scale = scaleX == 0
        ? scaleY
        : scaleY == 0
        ? scaleX
        : (scaleX < scaleY ? scaleX : scaleY);
    if (scale <= 0) return const [];

    final drawnWidth = spanLng * scale;
    final drawnHeight = spanLat * scale;
    final originX = pad + (inner.width - drawnWidth) / 2;
    final originY = pad + (inner.height - drawnHeight) / 2;

    Offset toOffset(List<double> point) {
      final dx = originX + (point[0] - minLng) * scale;
      final dy = originY + (maxLat - point[1]) * scale;
      return Offset(dx, dy);
    }

    Path pathFor(List<List<double>> line) {
      final path = Path();
      final first = toOffset(line.first);
      path.moveTo(first.dx, first.dy);
      for (var i = 1; i < line.length; i++) {
        final offset = toOffset(line[i]);
        path.lineTo(offset.dx, offset.dy);
      }
      return path;
    }

    return [for (final line in lines) pathFor(line)];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    for (final path in pathsFor(polylines, size)) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant RideRoutePainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.polylines != polylines;
  }
}
