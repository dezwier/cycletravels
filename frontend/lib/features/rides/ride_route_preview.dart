import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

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

/// Symbol layers in Mapbox light-v11 and dark-v11. The static image API can
/// hide only one layer per request, so a ride card composites one image per
/// layer. A label glyph or halo differs in the single image where its layer
/// was hidden, and that pixel is the land color. Roads match in every image,
/// so the card keeps the outlier.
const ridePreviewLabelLayers = [
  'road-label-simple',
  'waterway-label',
  'natural-line-label',
  'natural-point-label',
  'water-line-label',
  'water-point-label',
  'poi-label',
  'airport-label',
  'settlement-subdivision-label',
  'settlement-minor-label',
  'settlement-major-label',
  'state-label',
  'country-label',
  'continent-label',
];

String? routePreviewStaticMapUrl({
  required RoutePreviewBounds bounds,
  required int width,
  required int height,
  required Brightness brightness,
  bool showLabels = true,
  String? hiddenLabelLayer,
}) {
  final token = MapConfig.mapboxAccessToken;
  if (token.isEmpty) return null;
  final w = width.clamp(1, 1280);
  final h = height.clamp(1, 1280);
  final style = brightness == Brightness.dark ? 'dark-v11' : 'light-v11';
  final filter = showLabels || hiddenLabelLayer == null
      ? ''
      : hiddenLabelQuery(hiddenLabelLayer);
  return 'https://api.mapbox.com/styles/v1/mapbox/$style/static/'
      '${bounds.mapboxBbox}/${w}x$h@2x'
      '?access_token=$token&attribution=false&logo=false$filter';
}

/// One always-false filter. Mapbox allows a single `setfilter` per request.
String hiddenLabelQuery(String layer) {
  return '&setfilter=${Uri.encodeQueryComponent('["==",1,0]')}'
      '&layer_id=$layer';
}

const _labelFreeCacheLimit = 40;
final _labelFreeCache = <String, Uint8List>{};
final _labelFreeInflight = <String, Future<Uint8List?>>{};

class _MapFetchGate {
  static const _limit = 6;
  static int _active = 0;
  static final _waiting = <Completer<void>>[];

  static Future<T> run<T>(Future<T> Function() job) async {
    if (_active >= _limit) {
      final slot = Completer<void>();
      _waiting.add(slot);
      await slot.future;
    }
    _active++;
    try {
      return await job();
    } finally {
      _active--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }
}

String _labelFreeKey({
  required RoutePreviewBounds bounds,
  required int width,
  required int height,
  required Brightness brightness,
}) {
  return '${brightness.name}|$width|$height|${bounds.mapboxBbox}';
}

Future<Uint8List?> _labelFreeBytes({
  required RoutePreviewBounds bounds,
  required int width,
  required int height,
  required Brightness brightness,
}) {
  final key = _labelFreeKey(
    bounds: bounds,
    width: width,
    height: height,
    brightness: brightness,
  );
  final cached = _labelFreeCache[key];
  if (cached != null) return Future.value(cached);
  return _labelFreeInflight.putIfAbsent(key, () async {
    try {
      final bytes = await _composeLabelFreeMap(
        bounds: bounds,
        width: width,
        height: height,
        brightness: brightness,
      );
      if (bytes != null) {
        _labelFreeCache.remove(key);
        _labelFreeCache[key] = bytes;
        while (_labelFreeCache.length > _labelFreeCacheLimit) {
          _labelFreeCache.remove(_labelFreeCache.keys.first);
        }
      }
      return bytes;
    } finally {
      _labelFreeInflight.remove(key);
    }
  });
}

Future<Uint8List?> _fetchMapPng(String url) {
  return _MapFetchGate.run(() async {
    try {
      final file = await AppCache.instance.images.getSingleFile(url);
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  });
}

Future<ui.Image?> _decodeMapPng(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  } catch (_) {
    return null;
  }
}

int _median(List<int> values, List<int> scratch) {
  final n = values.length;
  for (var i = 0; i < n; i++) {
    scratch[i] = values[i];
  }
  scratch.sort();
  return scratch[n ~/ 2];
}

/// Keeps the pixel that disagrees with the others. That is the land color
/// under a label; identical pixels (roads, water, parks) stay as they are.
Future<Uint8List> _outlierRgba(
  List<Uint8List> layers,
  int width,
  int height,
) async {
  final n = layers.length;
  final out = Uint8List(width * height * 4);
  final rs = List<int>.filled(n, 0);
  final gs = List<int>.filled(n, 0);
  final bs = List<int>.filled(n, 0);
  final scratch = List<int>.filled(n, 0);
  for (var y = 0; y < height; y++) {
    if (y % 32 == 0) await Future<void>.delayed(Duration.zero);
    for (var x = 0; x < width; x++) {
      final o = (y * width + x) * 4;
      for (var k = 0; k < n; k++) {
        final src = layers[k];
        rs[k] = src[o];
        gs[k] = src[o + 1];
        bs[k] = src[o + 2];
      }
      final mr = _median(rs, scratch);
      final mg = _median(gs, scratch);
      final mb = _median(bs, scratch);
      var best = 0;
      var bestDist = -1;
      for (var k = 0; k < n; k++) {
        final dr = rs[k] - mr;
        final dg = gs[k] - mg;
        final db = bs[k] - mb;
        final dist = dr * dr + dg * dg + db * db;
        if (dist > bestDist) {
          bestDist = dist;
          best = k;
        }
      }
      final src = layers[best];
      out[o] = src[o];
      out[o + 1] = src[o + 1];
      out[o + 2] = src[o + 2];
      out[o + 3] = 255;
    }
  }
  return out;
}

Future<Uint8List?> _pngFromRgba(Uint8List rgba, int width, int height) async {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rgba,
    width,
    height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  final image = await completer.future;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<Uint8List?> _composeLabelFreeMap({
  required RoutePreviewBounds bounds,
  required int width,
  required int height,
  required Brightness brightness,
}) async {
  final urls = <String>[
    for (final layer in ridePreviewLabelLayers)
      if (routePreviewStaticMapUrl(
            bounds: bounds,
            width: width,
            height: height,
            brightness: brightness,
            showLabels: false,
            hiddenLabelLayer: layer,
          )
          case final url?)
        url,
  ];
  if (urls.isEmpty) return null;
  final fetched = await Future.wait(urls.map(_fetchMapPng));
  final pngs = <Uint8List>[];
  final raws = <Uint8List>[];
  int? imageWidth;
  int? imageHeight;
  for (final bytes in fetched) {
    if (bytes == null) continue;
    final image = await _decodeMapPng(bytes);
    if (image == null) continue;
    if (imageWidth == null) {
      imageWidth = image.width;
      imageHeight = image.height;
    } else if (image.width != imageWidth || image.height != imageHeight) {
      image.dispose();
      continue;
    }
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (raw == null) continue;
    pngs.add(bytes);
    raws.add(raw.buffer.asUint8List());
  }
  if (raws.isEmpty || imageWidth == null || imageHeight == null) return null;
  if (raws.length == 1) return pngs.first;
  final rgba = await _outlierRgba(raws, imageWidth, imageHeight);
  return _pngFromRgba(rgba, imageWidth, imageHeight);
}

class _LabelFreeMap extends StatefulWidget {
  const _LabelFreeMap({
    required this.bounds,
    required this.width,
    required this.height,
    required this.brightness,
  });

  final RoutePreviewBounds bounds;
  final int width;
  final int height;
  final Brightness brightness;

  @override
  State<_LabelFreeMap> createState() => _LabelFreeMapState();
}

class _LabelFreeMapState extends State<_LabelFreeMap> {
  Uint8List? _bytes;
  Object? _ticket;

  @override
  void initState() {
    super.initState();
    _bytes = _labelFreeCache[_cacheKey];
    if (_bytes == null) _load();
  }

  @override
  void didUpdateWidget(covariant _LabelFreeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bounds == widget.bounds &&
        oldWidget.width == widget.width &&
        oldWidget.height == widget.height &&
        oldWidget.brightness == widget.brightness) {
      return;
    }
    _bytes = _labelFreeCache[_cacheKey];
    if (_bytes == null) _load();
  }

  String get _cacheKey => _labelFreeKey(
    bounds: widget.bounds,
    width: widget.width,
    height: widget.height,
    brightness: widget.brightness,
  );

  void _load() {
    final ticket = Object();
    _ticket = ticket;
    unawaited(
      _labelFreeBytes(
        bounds: widget.bounds,
        width: widget.width,
        height: widget.height,
        brightness: widget.brightness,
      ).then((bytes) {
        if (!mounted || ticket != _ticket || bytes == null) return;
        setState(() => _bytes = bytes);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) return const SizedBox.shrink();
    return Image.memory(
      bytes,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
    );
  }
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
        return RidePreviewFade(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (bounds != null && MapConfig.mapboxAccessToken.isNotEmpty)
                _LabelFreeMap(
                  bounds: bounds,
                  width: paneWidth.round().clamp(1, 1280).toInt(),
                  height: paneHeight.round().clamp(1, 1280).toInt(),
                  brightness: isDark ? Brightness.dark : Brightness.light,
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
