import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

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

/// Uniform-scale placement of a bbox. With [slotSize], the route fills a
/// square the same size as the ride-card photo, immediately left of it.
class RoutePreviewPlacement {
  const RoutePreviewPlacement({
    required this.originX,
    required this.originY,
    required this.scale,
    required this.drawnWidth,
    required this.drawnHeight,
    required this.minX,
    required this.maxY,
  });

  final double originX;
  final double originY;
  final double scale;
  final double drawnWidth;
  final double drawnHeight;
  final double minX;
  final double maxY;

  static double mercatorY(double lat) {
    final latRad = (lat.clamp(-85.0, 85.0)) * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4 + latRad / 2));
  }

  static double projectX(double lng, {required bool mercator}) {
    return mercator ? lng * math.pi / 180.0 : lng;
  }

  static double projectY(double lat, {required bool mercator}) {
    return mercator ? mercatorY(lat) : lat;
  }

  static RoutePreviewPlacement? fit(
    RoutePreviewBounds bounds,
    Size pane, {
    bool mercator = false,
    double rightReserve = 0,
    double slotSize = 0,
    double slotPadding = 8,
  }) {
    final minX = projectX(bounds.minLng, mercator: mercator);
    final maxX = projectX(bounds.maxLng, mercator: mercator);
    final minY = projectY(bounds.minLat, mercator: mercator);
    final maxY = projectY(bounds.maxLat, mercator: mercator);
    final spanX = (maxX - minX).abs();
    final spanY = (maxY - minY).abs();
    if (pane.width <= 0 || pane.height <= 0) return null;

    final boxLeft = slotSize > 0
        ? pane.width - slotPadding - 2 * slotSize
        : 0.0;
    final boxTop = slotSize > 0 ? (pane.height - slotSize) / 2 : 0.0;
    final boxW = slotSize > 0
        ? slotSize
        : (pane.width - rightReserve).clamp(0.0, pane.width);
    final boxH = slotSize > 0 ? slotSize : pane.height;
    if (boxW <= 0 || boxH <= 0) return null;

    final scaleX = spanX < 1e-12 ? 0.0 : boxW / spanX;
    final scaleY = spanY < 1e-12 ? 0.0 : boxH / spanY;
    final scale = scaleX == 0
        ? scaleY
        : scaleY == 0
        ? scaleX
        : math.min(scaleX, scaleY);
    if (scale <= 0) return null;
    final drawnWidth = spanX * scale;
    final drawnHeight = spanY * scale;
    final alignEnd = slotSize <= 0 && rightReserve > 0;
    return RoutePreviewPlacement(
      originX:
          boxLeft + (alignEnd ? boxW - drawnWidth : (boxW - drawnWidth) / 2),
      originY: boxTop + (boxH - drawnHeight) / 2,
      scale: scale,
      drawnWidth: drawnWidth,
      drawnHeight: drawnHeight,
      minX: minX,
      maxY: maxY,
    );
  }

  Offset toOffset(List<double> point, {required bool mercator}) {
    final dx =
        originX + (projectX(point[0], mercator: mercator) - minX) * scale;
    final dy =
        originY + (maxY - projectY(point[1], mercator: mercator)) * scale;
    return Offset(dx, dy);
  }

  static double unprojectX(double x, {required bool mercator}) {
    return mercator ? x * 180.0 / math.pi : x;
  }

  static double unprojectY(double y, {required bool mercator}) {
    if (!mercator) return y;
    return (2 * math.atan(math.exp(y)) - math.pi / 2) * 180.0 / math.pi;
  }

  /// Geographic window that fills [pane] at this scale. Extra map is shown
  /// west (and north/south) so the left edge of every card lines up.
  RoutePreviewBounds paneViewport(Size pane, {required bool mercator}) {
    final minXv = minX - originX / scale;
    final maxXv = minXv + pane.width / scale;
    final maxYv = maxY + originY / scale;
    final minYv = maxYv - pane.height / scale;
    return RoutePreviewBounds(
      minLng: unprojectX(minXv, mercator: mercator).clamp(-180.0, 180.0),
      minLat: unprojectY(minYv, mercator: mercator).clamp(-85.0, 85.0),
      maxLng: unprojectX(maxXv, mercator: mercator).clamp(-180.0, 180.0),
      maxLat: unprojectY(maxYv, mercator: mercator).clamp(-85.0, 85.0),
    );
  }
}

/// Symbol layers in Mapbox light-v11 and dark-v11. The static image API can
/// hide only one layer per request, so a ride card composites one image per
/// layer. A label glyph or halo differs in the single image where its layer
/// was hidden, and that pixel is the land color. Roads match in every image,
/// so the card keeps the outlier.
/// Layers that actually draw names on light-v11 / dark-v11 at card zoom.
/// Fewer fetches keeps the first paint fast; outlier compositing still
/// removes those labels.
const ridePreviewLabelLayers = [
  'road-label-simple',
  'poi-label',
  'settlement-subdivision-label',
  'settlement-minor-label',
  'settlement-major-label',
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

/// Static-map size for a card preview. Width is fixed so the cache stays
/// stable; height follows the pane so the image is not stretched.
const ridePreviewMapWidth = 320;
const ridePreviewMapHeight = 180;

({int width, int height}) ridePreviewRenderSize(Size pane) {
  const width = ridePreviewMapWidth;
  if (!(pane.width > 0) || !(pane.height > 0)) {
    return (width: width, height: ridePreviewMapHeight);
  }
  final height = (width * pane.height / pane.width).round().clamp(32, 256);
  return (width: width, height: height);
}

final _previewInflight = <String, Future<Uint8List?>>{};

/// Round a fitted bbox so the same route keeps one cache entry.
RoutePreviewBounds stablePreviewBounds(RoutePreviewBounds bounds) {
  double round(double value) => double.parse(value.toStringAsFixed(5));
  return RoutePreviewBounds(
    minLng: round(bounds.minLng),
    minLat: round(bounds.minLat),
    maxLng: round(bounds.maxLng),
    maxLat: round(bounds.maxLat),
  );
}

String ridePreviewCacheKey({
  required String activityId,
  required RoutePreviewBounds bounds,
  required Brightness brightness,
  int width = ridePreviewMapWidth,
  int height = ridePreviewMapHeight,
}) {
  final id = activityId.trim().isEmpty ? 'route' : activityId.trim();
  String q(double value) => value.toStringAsFixed(5);
  return '$id/map/${brightness.name}/${width}x$height/'
      '${q(bounds.minLng)}_${q(bounds.minLat)}_${q(bounds.maxLng)}_${q(bounds.maxLat)}';
}

String rideStillCacheKey(String activityId, String source) {
  final safe = source.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  return '$activityId/still/$safe';
}

/// Reads a finished preview from [AppCache]. [compose] runs only when that
/// entry is missing.
Future<Uint8List?> loadRidePreview({
  required String key,
  required Future<Uint8List?> Function() compose,
}) {
  final pending = _previewInflight[key];
  if (pending != null) return pending;
  final future = _readOrComposePreview(key, compose);
  _previewInflight[key] = future;
  return future.whenComplete(() {
    if (identical(_previewInflight[key], future)) {
      _previewInflight.remove(key);
    }
  });
}

Future<Uint8List?> _readOrComposePreview(
  String key,
  Future<Uint8List?> Function() compose,
) async {
  final cached = await AppCache.instance.readPreview(key);
  if (cached != null) return cached;
  final bytes = await compose();
  if (bytes == null) return null;
  await AppCache.instance.writePreview(key, bytes);
  return bytes;
}

class _MapFetchGate {
  static const _limit = 8;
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

Future<Uint8List?> _fetchMapPng(String url) {
  return _MapFetchGate.run(() async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }
      return response.bodyBytes;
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
  void Function(Uint8List bytes)? onPreview,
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
  var previewSent = false;
  final fetched = await Future.wait(
    urls.map((url) async {
      final bytes = await _fetchMapPng(url);
      if (bytes != null && !previewSent) {
        previewSent = true;
        onPreview?.call(bytes);
      }
      return bytes;
    }),
  );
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
    required this.cacheKey,
    required this.bounds,
    required this.brightness,
    required this.pane,
  });

  final String cacheKey;
  final RoutePreviewBounds bounds;
  final Brightness brightness;
  final Size pane;

  @override
  State<_LabelFreeMap> createState() => _LabelFreeMapState();
}

class _LabelFreeMapState extends State<_LabelFreeMap> {
  Uint8List? _bytes;
  Object? _ticket;

  @override
  void initState() {
    super.initState();
    _bytes = AppCache.instance.peekPreview(widget.cacheKey);
    if (_bytes == null) _load();
  }

  @override
  void didUpdateWidget(covariant _LabelFreeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheKey == widget.cacheKey) return;
    _bytes = AppCache.instance.peekPreview(widget.cacheKey);
    if (_bytes == null) _load();
  }

  void _load() {
    final ticket = Object();
    _ticket = ticket;
    final size = ridePreviewRenderSize(widget.pane);
    unawaited(
      loadRidePreview(
        key: widget.cacheKey,
        compose: () => _composeLabelFreeMap(
          bounds: widget.bounds,
          width: size.width,
          height: size.height,
          brightness: widget.brightness,
          onPreview: (bytes) {
            if (!mounted || ticket != _ticket || _bytes != null) return;
            setState(() => _bytes = bytes);
          },
        ),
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
    this.rightReserve = 0,
    this.bounds,
  });

  final List<List<double>> points;
  final List<List<List<double>>> polylines;
  final String? colorHex;
  final double? paintWidth;
  final double? paintHeight;
  final bool mercator;
  final double rightReserve;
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
          rightReserve: rightReserve,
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
    this.activityId = '',
    this.rightSlot = 0,
    this.rightSlotPadding = 8,
  });

  final List<List<double>> points;
  final String? colorHex;
  final String activityId;

  /// Square cutout reserved on the right (same size as the ride-card photo).
  /// The route keeps its aspect ratio and sits in the map left of that slot,
  /// even when no photo is shown. Zero keeps the fitted bounds as they are.
  final double rightSlot;
  final double rightSlotPadding;

  static const double width = 92;
  static const double height = 62;

  /// How far into the empty space left of the route square the map tiles
  /// begin. The contour stays put; more of the card text sits on the card.
  static const mapStartInLeftover = 0.7;

  static const mapKey = ValueKey('ride-card-map');

  static double mapLeftInset({
    required double paneWidth,
    required double slotSize,
    double slotPadding = 8,
  }) {
    if (slotSize <= 0) return 0;
    final squareLeft = paneWidth - slotPadding - 2 * slotSize;
    if (squareLeft <= 0) return 0;
    return squareLeft * mapStartInLeftover;
  }

  double _slotSize(double paneHeight) {
    if (rightSlot <= 0) return 0;
    return (paneHeight - 2 * rightSlotPadding).clamp(0.0, rightSlot);
  }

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
        final fitted = RoutePreviewBounds.fromPolylines(
          polylines,
          padFraction: 0.12,
        );
        final slot = _slotSize(paneHeight);
        final pane = Size(paneWidth, paneHeight);
        final place = fitted == null
            ? null
            : RoutePreviewPlacement.fit(
                fitted,
                pane,
                mercator: true,
                slotSize: slot,
                slotPadding: rightSlotPadding,
              );
        final render = ridePreviewRenderSize(pane);
        final bounds = place == null
            ? null
            : stablePreviewBounds(place.paneViewport(pane, mercator: true));
        final mapLeft = RideRouteMiniMap.mapLeftInset(
          paneWidth: paneWidth,
          slotSize: slot,
          slotPadding: rightSlotPadding,
        );
        final brightness = Theme.of(context).brightness;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            if (bounds != null && MapConfig.mapboxAccessToken.isNotEmpty)
              Positioned(
                key: RideRouteMiniMap.mapKey,
                left: mapLeft,
                top: 0,
                right: 0,
                bottom: 0,
                child: RidePreviewFade(
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerRight,
                      minWidth: paneWidth,
                      maxWidth: paneWidth,
                      minHeight: paneHeight,
                      maxHeight: paneHeight,
                      child: _LabelFreeMap(
                        cacheKey: ridePreviewCacheKey(
                          activityId: activityId,
                          bounds: bounds,
                          brightness: brightness,
                          width: render.width,
                          height: render.height,
                        ),
                        bounds: bounds,
                        brightness: brightness,
                        pane: pane,
                      ),
                    ),
                  ),
                ),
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
    this.rightReserve = 0,
    this.bounds,
  });

  final List<List<List<double>>> polylines;
  final Color color;
  final bool mercator;
  final double rightReserve;
  final RoutePreviewBounds? bounds;

  static double mercatorY(double lat) => RoutePreviewPlacement.mercatorY(lat);

  static List<Path> pathsFor(
    List<List<List<double>>> polylines,
    Size size, {
    bool mercator = false,
    double rightReserve = 0,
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
    final place = RoutePreviewPlacement.fit(
      view,
      size,
      mercator: mercator,
      rightReserve: rightReserve,
    );
    if (place == null) return const [];

    Path pathFor(List<List<double>> line) {
      final path = Path();
      final first = place.toOffset(line.first, mercator: mercator);
      path.moveTo(first.dx, first.dy);
      for (var i = 1; i < line.length; i++) {
        final offset = place.toOffset(line[i], mercator: mercator);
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
      rightReserve: rightReserve,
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
        oldDelegate.rightReserve != rightReserve ||
        oldDelegate.bounds != bounds;
  }
}
