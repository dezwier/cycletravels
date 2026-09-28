import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config/map_config.dart';
import '../../shared/cache/app_cache.dart';
import '../map/ride_line_style.dart';
import '../stories/story_route_color_picker.dart';

class RoutePreviewBounds {
  const RoutePreviewBounds({
    required this.minLng,
    required this.minLat,
    required this.maxLng,
    required this.maxLat,
  });

  final double minLng;
  final double minLat;
  final double maxLng;
  final double maxLat;

  static RoutePreviewBounds? fromPolylines(
    List<List<List<double>>> polylines, {
    double padFraction = 0.18,
    double extraPadWestFraction = 0,
  }) {
    final lines = [
      for (final line in polylines)
        if (line.length >= 2) line,
    ];
    if (lines.isEmpty) return null;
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
    var spanLng = (maxLng - minLng).abs();
    var spanLat = (maxLat - minLat).abs();
    if (spanLng < 1e-5) spanLng = 0.02;
    if (spanLat < 1e-5) spanLat = 0.02;
    final padLng = spanLng * padFraction;
    final padLat = spanLat * padFraction;
    final extraWest = spanLng * extraPadWestFraction;
    return RoutePreviewBounds(
      minLng: (minLng - padLng - extraWest).clamp(-180.0, 180.0),
      minLat: (minLat - padLat).clamp(-85.0, 85.0),
      maxLng: (maxLng + padLng).clamp(-180.0, 180.0),
      maxLat: (maxLat + padLat).clamp(-85.0, 85.0),
    );
  }

  /// Grow the western edge so extra map can sit under a left-hand photo fade
  /// while the original bbox stays in the remaining (right) part of the pane.
  RoutePreviewBounds expandWest(double widthFraction) {
    if (widthFraction <= 0) return this;
    final span = (maxLng - minLng).abs();
    if (span < 1e-12) return this;
    return RoutePreviewBounds(
      minLng: (minLng - span * widthFraction).clamp(-180.0, 180.0),
      minLat: minLat,
      maxLng: maxLng,
      maxLat: maxLat,
    );
  }

  /// Grow the eastern edge so the original bbox stays in the left part of a
  /// wider pane. [widthFraction] is the extra width relative to the current span.
  RoutePreviewBounds expandEast(double widthFraction) {
    if (widthFraction <= 0) return this;
    final span = (maxLng - minLng).abs();
    if (span < 1e-12) return this;
    return RoutePreviewBounds(
      minLng: minLng,
      minLat: minLat,
      maxLng: (maxLng + span * widthFraction).clamp(-180.0, 180.0),
      maxLat: maxLat,
    );
  }

  String get mapboxBbox => '[$minLng,$minLat,$maxLng,$maxLat]';

  @override
  bool operator ==(Object other) {
    return other is RoutePreviewBounds &&
        other.minLng == minLng &&
        other.minLat == minLat &&
        other.maxLng == maxLng &&
        other.maxLat == maxLat;
  }

  @override
  int get hashCode => Object.hash(minLng, minLat, maxLng, maxLat);
}

String? routePreviewStaticMapUrl({
  required RoutePreviewBounds bounds,
  required int width,
  required int height,
  required Brightness brightness,
}) {
  final token = MapConfig.mapboxAccessToken;
  if (token.isEmpty) return null;
  final w = width.clamp(1, 1280);
  final h = height.clamp(1, 1280);
  final style = brightness == Brightness.dark ? 'dark-v11' : 'light-v11';
  return 'https://api.mapbox.com/styles/v1/mapbox/$style/static/'
      '${bounds.mapboxBbox}/${w}x$h@2x'
      '?access_token=$token&attribution=false&logo=false';
}

/// Bare polyline sketch for ride list rows and story cards — no map tiles.
class RideRoutePreview extends StatelessWidget {
  const RideRoutePreview({
    super.key,
    this.points = const [],
    this.polylines = const [],
    this.colorHex,
    this.paintWidth,
    this.paintHeight,
    this.mercator = false,
    this.bounds,
  });

  final List<List<double>> points;
  final List<List<List<double>>> polylines;
  final String? colorHex;
  final double? paintWidth;
  final double? paintHeight;
  final bool mercator;
  final RoutePreviewBounds? bounds;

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
        painter: RideRoutePainter(
          polylines: resolvedPolylines,
          color: color,
          mercator: mercator,
          bounds: bounds,
        ),
      ),
    );
  }
}

/// Left-edge fade shared by the route map and ride-card media.
class RidePreviewFade extends StatelessWidget {
  const RidePreviewFade({super.key, required this.child});

  final Widget child;

  static const opaqueStop = 0.42;

  static const gradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0x00FFFFFF),
      Color(0x88FFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
    ],
    stops: [0.0, 0.18, opaqueStop, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => gradient.createShader(rect),
      child: child,
    );
  }
}

/// Static map plus contour for ride list rows, faded into the card on the left.
class RideRouteMiniMap extends StatelessWidget {
  const RideRouteMiniMap({
    super.key,
    this.points = const [],
    this.colorHex,
    this.eastPadFraction = 0,
  });

  final List<List<double>> points;
  final String? colorHex;

  /// Extra map on the east, as a fraction of the fitted span, so the route
  /// stays in the left of this pane while tiles run under a photo fade.
  final double eastPadFraction;

  static const double width = 92;
  static const double height = 62;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final paneWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : width;
        final paneHeight =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
            ? constraints.maxHeight
            : height;
        final polylines = [points];
        final bounds = RoutePreviewBounds.fromPolylines(
          polylines,
          padFraction: 0.28,
        )?.expandEast(eastPadFraction);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final url = bounds == null
            ? null
            : routePreviewStaticMapUrl(
                bounds: bounds,
                width: paneWidth.round().clamp(1, 1280),
                height: paneHeight.round().clamp(1, 1280),
                brightness: isDark ? Brightness.dark : Brightness.light,
              );
        return RidePreviewFade(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url != null)
                AppCachedImage(
                  imageUrl: url,
                  fit: BoxFit.fill,
                  fadeInDuration: Duration.zero,
                  errorWidget: (context, url, error) => const SizedBox.shrink(),
                  placeholder: (context, url) => const SizedBox.shrink(),
                ),
              RideRoutePreview(
                points: points,
                colorHex: colorHex,
                paintWidth: paneWidth,
                paintHeight: paneHeight,
                mercator: true,
                bounds: bounds,
              ),
            ],
          ),
        );
      },
    );
  }
}

class RideRoutePainter extends CustomPainter {
  const RideRoutePainter({
    required this.polylines,
    required this.color,
    this.mercator = false,
    this.bounds,
  });

  final List<List<List<double>>> polylines;
  final Color color;
  final bool mercator;
  final RoutePreviewBounds? bounds;

  static double mercatorY(double lat) {
    final latRad = (lat.clamp(-85.0, 85.0)) * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4 + latRad / 2));
  }

  static List<Path> pathsFor(
    List<List<List<double>>> polylines,
    Size size, {
    bool mercator = false,
    RoutePreviewBounds? bounds,
  }) {
    final lines = [
      for (final line in polylines)
        if (line.length >= 2) line,
    ];
    if (lines.isEmpty) return const [];

    final view =
        bounds ?? RoutePreviewBounds.fromPolylines(polylines, padFraction: 0);
    if (view == null) return const [];

    double projectX(double lng) => mercator ? lng * math.pi / 180.0 : lng;
    double projectY(double lat) => mercator ? mercatorY(lat) : lat;

    final minX = projectX(view.minLng);
    final maxX = projectX(view.maxLng);
    final minY = projectY(view.minLat);
    final maxY = projectY(view.maxLat);

    const pad = 0.0;
    final inner = Size(size.width - pad * 2, size.height - pad * 2);
    if (inner.width <= 0 || inner.height <= 0) return const [];

    final spanX = (maxX - minX).abs();
    final spanY = (maxY - minY).abs();
    final scaleX = spanX < 1e-12 ? 0.0 : inner.width / spanX;
    final scaleY = spanY < 1e-12 ? 0.0 : inner.height / spanY;
    final scale = scaleX == 0
        ? scaleY
        : scaleY == 0
        ? scaleX
        : (scaleX < scaleY ? scaleX : scaleY);
    if (scale <= 0) return const [];

    final drawnWidth = spanX * scale;
    final drawnHeight = spanY * scale;
    final originX = pad + (inner.width - drawnWidth) / 2;
    final originY = pad + (inner.height - drawnHeight) / 2;

    Offset toOffset(List<double> point) {
      final dx = originX + (projectX(point[0]) - minX) * scale;
      final dy = originY + (maxY - projectY(point[1])) * scale;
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
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    for (final path in pathsFor(
      polylines,
      size,
      mercator: mercator,
      bounds: bounds,
    )) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant RideRoutePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.polylines != polylines ||
        oldDelegate.mercator != mercator ||
        oldDelegate.bounds != bounds;
  }
}
