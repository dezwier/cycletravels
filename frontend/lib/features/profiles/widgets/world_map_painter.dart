import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../exploration_stats.dart';

enum WorldMapMode { countries, cells }

class WorldCountry {
  const WorldCountry({required this.code, required this.polygons});

  final String code;

  /// Polygons, each a list of rings, each ring a list of `[lng, lat]` points.
  final List<List<List<List<double>>>> polygons;
}

class WorldMapPainter extends CustomPainter {
  const WorldMapPainter({
    required this.countries,
    required this.visitedCodes,
    required this.cells,
    required this.mode,
    required this.land,
    required this.water,
    required this.ridden,
  });

  final List<WorldCountry> countries;
  final List<String> visitedCodes;
  final List<List<int>> cells;
  final WorldMapMode mode;
  final Color land;
  final Color water;
  final Color ridden;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = water);
    final view = _MercatorView(size);
    final visited = visitedCodes.toSet();
    final landPaint = Paint()
      ..color = land
      ..style = PaintingStyle.fill;
    final riddenPaint = Paint()
      ..color = ridden
      ..style = PaintingStyle.fill;
    for (final country in countries) {
      final highlight =
          mode == WorldMapMode.countries && visited.contains(country.code);
      canvas.drawPath(
        view.pathFor(country),
        highlight ? riddenPaint : landPaint,
      );
    }
    if (mode != WorldMapMode.cells) return;
    for (final cell in cells) {
      if (cell.length < 2) continue;
      final offset = view.toOffset(
        kmCellCenterLng(cell[0], cell[1]),
        kmCellCenterLat(cell[0]),
      );
      canvas.drawRect(
        Rect.fromLTWH(
          offset.dx.floorToDouble(),
          offset.dy.floorToDouble(),
          1,
          1,
        ),
        riddenPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WorldMapPainter oldDelegate) {
    return oldDelegate.mode != mode ||
        oldDelegate.land != land ||
        oldDelegate.water != water ||
        oldDelegate.ridden != ridden ||
        oldDelegate.countries != countries ||
        oldDelegate.visitedCodes != visitedCodes ||
        oldDelegate.cells != cells;
  }
}

class _MercatorView {
  _MercatorView(Size size) {
    minX = -math.pi;
    maxX = math.pi;
    minY = mercatorY(-85);
    maxY = mercatorY(85);
    final spanX = maxX - minX;
    final spanY = maxY - minY;
    final scale = math.min(size.width / spanX, size.height / spanY);
    final drawnWidth = spanX * scale;
    final drawnHeight = spanY * scale;
    originX = (size.width - drawnWidth) / 2;
    originY = (size.height - drawnHeight) / 2;
    this.scale = scale;
  }

  late final double minX;
  late final double maxX;
  late final double minY;
  late final double maxY;
  late final double scale;
  late final double originX;
  late final double originY;

  static double mercatorY(double lat) {
    final latRad = lat.clamp(-85.0, 85.0) * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4 + latRad / 2));
  }

  Offset toOffset(double lng, double lat) {
    final x = originX + (lng * math.pi / 180.0 - minX) * scale;
    final y = originY + (maxY - mercatorY(lat)) * scale;
    return Offset(x, y);
  }

  Path pathFor(WorldCountry country) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final polygon in country.polygons) {
      for (final ring in polygon) {
        if (ring.length < 3) continue;
        final first = toOffset(ring.first[0], ring.first[1]);
        path.moveTo(first.dx, first.dy);
        for (var i = 1; i < ring.length; i++) {
          final point = toOffset(ring[i][0], ring[i][1]);
          path.lineTo(point.dx, point.dy);
        }
        path.close();
      }
    }
    return path;
  }
}
