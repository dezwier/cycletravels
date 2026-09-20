import 'package:flutter/material.dart';

import '../rides/ride_route_preview.dart';
import 'story_detail_page.dart';
import 'story_image_cache.dart';

const storyOverviewCardHeight = 152.0;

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

class StoryOverviewCard extends StatelessWidget {
  const StoryOverviewCard({
    super.key,
    required this.story,
    this.onDeleted,
    this.cardColor,
  });

  final Map<String, dynamic> story;
  final VoidCallback? onDeleted;
  final Color? cardColor;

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
    final routeColor = story['route_color'] as String?;
    final storyId = story['id'] as String?;

    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      color: backgroundColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: InkWell(
        onTap: () {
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
              final imageWidth = width * 0.68;
              final contourWidth = width * 0.46;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (preview.isNotEmpty)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: contourWidth,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 12, 12, 12),
                        child: RideRoutePreview(
                          polylines: preview,
                          colorHex: routeColor,
                          paintWidth: contourWidth - 20,
                          paintHeight: storyOverviewCardHeight - 24,
                        ),
                      ),
                    )
                  else
                    Positioned(
                      right: 16,
                      top: 0,
                      bottom: 0,
                      child: Icon(
                        Icons.route,
                        color: isDark ? Colors.grey[700] : Colors.grey[400],
                      ),
                    ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: imageWidth,
                    child: _CoverFade(imageUrl: imageUrl, isDark: isDark),
                  ),
                  Positioned(
                    left: 0,
                    bottom: 0,
                    width: imageWidth * 0.92,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xA8000000), Color(0x00000000)],
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 28, 16, 12),
                        child: Text(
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
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CoverFade extends StatelessWidget {
  const _CoverFade({required this.imageUrl, required this.isDark});

  final String? imageUrl;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final placeholderColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final iconColor = isDark ? Colors.grey[600]! : Colors.grey[500]!;
    final child = imageUrl == null
        ? ColoredBox(
            color: placeholderColor,
            child: Center(child: Icon(Icons.image, size: 36, color: iconColor)),
          )
        : StoryCachedImage(
            imageUrl: imageUrl!,
            width: double.infinity,
            height: double.infinity,
            placeholder: (context, url) => ColoredBox(
              color: placeholderColor,
              child: const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            errorWidget: (context, url, error) => ColoredBox(
              color: placeholderColor,
              child: Center(
                child: Icon(Icons.broken_image, size: 36, color: iconColor),
              ),
            ),
          );
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) {
        return const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, Colors.white, Colors.transparent],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect);
      },
      child: child,
    );
  }
}
