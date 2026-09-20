import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';

import '../../core/config/map_config.dart';
import '../rides/ride_route_preview.dart';
import 'story_detail_page.dart';
import 'story_image_cache.dart';

const storyOverviewCardHeight = 168.0;
const _imageFraction = 2 / 3;
const _mapFraction = 1 / 3;
const _fadeFraction = 0.16;

List<T> reorderItems<T>(List<T> items, int oldIndex, int newIndex) {
  final next = List<T>.from(items);
  var dest = newIndex;
  if (dest > oldIndex) dest -= 1;
  final item = next.removeAt(oldIndex);
  next.insert(dest, item);
  return next;
}

List<List<List<double>>> storyPreviewFromJson(Object? raw) {
  if (raw is! List) return const [];
  final lines = <List<List<double>>>[];
  for (final line in raw) {
    if (line is! List) continue;
    final points = <List<double>>[];
    for (final item in line) {
      if (item is! List || item.length < 2) continue;
      final lng = _asDouble(item[0]);
      final lat = _asDouble(item[1]);
      if (lng == null || lat == null) continue;
      points.add([lng, lat]);
    }
    if (points.length >= 2) lines.add(points);
  }
  return lines;
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

DateTime? storyDateFromJson(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw.trim());
  }
  return null;
}

String storyKmLabel(double? distanceM) {
  if (distanceM == null || distanceM <= 0) return '';
  final km = distanceM / 1000.0;
  if (km >= 100) return '${km.round()} km';
  if (km >= 10) return '${km.toStringAsFixed(0)} km';
  return '${km.toStringAsFixed(1)} km';
}

String storyDateRangeLabel(DateTime? start, DateTime? end) {
  if (start == null && end == null) return '';
  final first = start ?? end!;
  final last = end ?? start!;
  final a = first.isBefore(last) ? first : last;
  final b = first.isBefore(last) ? last : first;
  if (a.year == b.year && a.month == b.month) {
    return DateFormat('MMM y').format(a);
  }
  if (a.year == b.year) {
    return '${DateFormat('MMM').format(a)} - ${DateFormat('MMM y').format(b)}';
  }
  return '${DateFormat('MMM y').format(a)} - ${DateFormat('MMM y').format(b)}';
}

String storyOverviewSubtitle({
  double? distanceM,
  DateTime? firstActivityAt,
  DateTime? lastActivityAt,
}) {
  final parts = <String>[
    storyKmLabel(distanceM),
    storyDateRangeLabel(firstActivityAt, lastActivityAt),
  ].where((part) => part.isNotEmpty).toList();
  return parts.join(' · ');
}

String? storyStaticMapUrl({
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

class StoryOverviewCard extends StatelessWidget {
  const StoryOverviewCard({
    super.key,
    required this.story,
    this.onDeleted,
    this.cardColor,
    this.onSelect,
  });

  final Map<String, dynamic> story;
  final VoidCallback? onDeleted;
  final Color? cardColor;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        cardColor ?? (isDark ? Colors.grey[900]! : Colors.grey[100]!);
    final title = story['title'] as String? ?? 'Untitled';
    final imageUrlRaw = story['image_url'];
    final imageUrl =
        (imageUrlRaw != null && imageUrlRaw.toString().trim().isNotEmpty)
        ? imageUrlRaw.toString().trim()
        : null;
    final preview = storyPreviewFromJson(story['preview']);
    final visibleBounds = RoutePreviewBounds.fromPolylines(
      preview,
      padFraction: 0.26,
    );
    final routeColor = story['route_color'] as String?;
    final storyId = story['id'] as String?;
    final subtitle = storyOverviewSubtitle(
      distanceM: _asDouble(story['distance_m']),
      firstActivityAt: storyDateFromJson(story['first_activity_at']),
      lastActivityAt: storyDateFromJson(story['last_activity_at']),
    );

    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      color: backgroundColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: InkWell(
        onTap: () {
          if (onSelect != null) {
            onSelect!();
            return;
          }
          if (storyId == null) return;
          showStoryDrawer(
            context,
            storyId: storyId,
            initialStoryData: story,
            onDeleted: onDeleted,
          );
        },
        child: SizedBox(
          height: storyOverviewCardHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final junction = width * _imageFraction;
              final fadeWidth = (width * _fadeFraction).clamp(48.0, 72.0);
              final fadeStart = junction - fadeWidth / 2;
              final fadeEnd = junction + fadeWidth / 2;
              const edgePad = 12.0;
              final mapVisible = width * _mapFraction;
              final mapPaneWidth = width - (fadeStart - edgePad);
              // Center in the clear map plus only the map-side half of the fade.
              final targetWidth = mapVisible - fadeWidth / 4;
              final mapBounds = visibleBounds?.expandWest(
                (mapPaneWidth - targetWidth) / targetWidth,
              );
              final photo = _CoverWithTitle(
                imageUrl: imageUrl,
                isDark: isDark,
                title: title,
                subtitle: subtitle,
              );
              if (preview.isEmpty) {
                return Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      right: 16,
                      top: 0,
                      bottom: 0,
                      child: Icon(
                        Icons.route,
                        color: isDark ? Colors.grey[700] : Colors.grey[400],
                      ),
                    ),
                    photo,
                  ],
                );
              }
              return _IsolateLayer(
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    _PlusLayer(
                      child: _HorizontalFade(
                        fadeStart: fadeStart,
                        fadeEnd: fadeEnd,
                        opaqueOnLeft: false,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SizedBox(
                            width: mapPaneWidth,
                            child: _MapPane(
                              polylines: preview,
                              bounds: mapBounds,
                              routeColor: routeColor,
                              isDark: isDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _PlusLayer(
                      child: _HorizontalFade(
                        fadeStart: fadeStart,
                        fadeEnd: fadeEnd,
                        opaqueOnLeft: true,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: fadeEnd + edgePad,
                            child: photo,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MapPane extends StatelessWidget {
  const _MapPane({
    required this.polylines,
    required this.bounds,
    required this.routeColor,
    required this.isDark,
  });

  final List<List<List<double>>> polylines;
  final RoutePreviewBounds? bounds;
  final String? routeColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final url = bounds == null
            ? null
            : storyStaticMapUrl(
                bounds: bounds!,
                width: width.round().clamp(1, 1280),
                height: height.round().clamp(1, 1280),
                brightness: isDark ? Brightness.dark : Brightness.light,
              );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (url != null)
              StoryCachedImage(
                imageUrl: url,
                width: width,
                height: height,
                fit: BoxFit.fill,
              ),
            RideRoutePreview(
              polylines: polylines,
              colorHex: routeColor,
              paintWidth: width,
              paintHeight: height,
              mercator: true,
              bounds: bounds,
            ),
          ],
        );
      },
    );
  }
}

class _HorizontalFade extends StatelessWidget {
  const _HorizontalFade({
    required this.child,
    required this.fadeStart,
    required this.fadeEnd,
    required this.opaqueOnLeft,
  });

  final Widget child;
  final double fadeStart;
  final double fadeEnd;
  final bool opaqueOnLeft;

  static double _smootherstep(double x) {
    final t = x.clamp(0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
  }

  static Color _alpha(double opacity) {
    return Color.fromARGB(
      (255.0 * opacity.clamp(0.0, 1.0)).round(),
      255,
      255,
      255,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final startT = (fadeStart / width).clamp(0.0, 0.999);
        final endT = (fadeEnd / width).clamp(startT + 0.001, 1.0);
        const samples = 18;
        final stops = <double>[0.0];
        final colors = <Color>[_alpha(opaqueOnLeft ? 1 : 0)];
        void addStop(double stop, double opacity) {
          if (stop - stops.last < 0.0008) return;
          stops.add(stop);
          colors.add(_alpha(opacity));
        }

        addStop(startT, opaqueOnLeft ? 1 : 0);
        for (var i = 1; i <= samples; i++) {
          final u = i / samples;
          final opacity = opaqueOnLeft
              ? 1 - _smootherstep(u)
              : _smootherstep(u);
          addStop(startT + (endT - startT) * u, opacity);
        }
        addStop(1.0, opaqueOnLeft ? 0 : 1);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: colors,
              stops: stops,
            ).createShader(rect);
          },
          child: child,
        );
      },
    );
  }
}

class _CoverWithTitle extends StatelessWidget {
  const _CoverWithTitle({
    required this.imageUrl,
    required this.isDark,
    required this.title,
    required this.subtitle,
  });

  final String? imageUrl;
  final bool isDark;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _CoverImage(imageUrl: imageUrl, isDark: isDark),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              return const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x99FFFFFF),
                  Color(0x00FFFFFF),
                ],
                stops: [0.0, 0.38, 0.68, 1.0],
              ).createShader(rect);
            },
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xB3000000), Color(0x00FFFFFF)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 28, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        shadows: [
                          Shadow(color: Color(0x66000000), blurRadius: 6),
                        ],
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1.2,
                          shadows: [
                            Shadow(color: Color(0x66000000), blurRadius: 4),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _IsolateLayer extends SingleChildRenderObjectWidget {
  const _IsolateLayer({required Widget child}) : super(child: child);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIsolateLayer();
}

class _RenderIsolateLayer extends RenderProxyBox {
  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.saveLayer(offset & size, Paint());
    super.paint(context, offset);
    context.canvas.restore();
  }
}

class _PlusLayer extends SingleChildRenderObjectWidget {
  const _PlusLayer({required Widget child}) : super(child: child);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPlusLayer();
}

class _RenderPlusLayer extends RenderProxyBox {
  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.saveLayer(
      offset & size,
      Paint()..blendMode = BlendMode.plus,
    );
    super.paint(context, offset);
    context.canvas.restore();
  }
}

class _CoverImage extends StatelessWidget {
  const _CoverImage({required this.imageUrl, required this.isDark});

  final String? imageUrl;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final placeholderColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final iconColor = isDark ? Colors.grey[600]! : Colors.grey[500]!;
    if (imageUrl == null) {
      return ColoredBox(
        color: placeholderColor,
        child: Center(child: Icon(Icons.image, size: 36, color: iconColor)),
      );
    }
    return StoryCachedImage(
      imageUrl: imageUrl!,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      placeholder: (context, url) => ColoredBox(color: placeholderColor),
      errorWidget: (context, url, error) => ColoredBox(
        color: placeholderColor,
        child: Center(
          child: Icon(Icons.broken_image, size: 36, color: iconColor),
        ),
      ),
    );
  }
}
