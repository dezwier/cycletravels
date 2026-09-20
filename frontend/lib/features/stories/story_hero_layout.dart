import 'package:flutter/material.dart';

class StoryHeroSizes {
  const StoryHeroSizes({required this.bannerHeight, required this.mapHeight});

  final double bannerHeight;
  final double mapHeight;
}

/// Landscape banner plus the leftover viewport for a roughly square map.
class StoryHeroLayout {
  static const double landscapeRatio = 16 / 9;
  static const double minMapRatio = 0.75;

  static StoryHeroSizes sizes({
    required double width,
    required double viewportHeight,
    required bool hasImage,
  }) {
    final safeWidth = width < 1 ? 1.0 : width;
    final safeHeight = viewportHeight < 0 ? 0.0 : viewportHeight;
    if (!hasImage) {
      return StoryHeroSizes(bannerHeight: 0, mapHeight: safeHeight);
    }
    final landscape = safeWidth / landscapeRatio;
    final minMap = safeWidth * minMapRatio;
    var banner = landscape;
    var map = safeHeight - banner;
    if (map < minMap) {
      banner = (safeHeight - minMap).clamp(0.0, landscape);
      map = safeHeight - banner;
    }
    if (map < 0) {
      banner = safeHeight;
      map = 0;
    }
    return StoryHeroSizes(bannerHeight: banner, mapHeight: map);
  }
}

class StoryBannerImage extends StatelessWidget {
  const StoryBannerImage({
    super.key,
    required this.imageUrl,
    required this.height,
  });

  final String imageUrl;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Image.network(
          imageUrl,
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          headers: const {'Accept': 'image/*'},
          errorBuilder: (context, error, stackTrace) =>
              _StoryBannerPlaceholder(height: height),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return _StoryBannerPlaceholder(height: height, loading: true);
          },
        ),
      ),
    );
  }
}

class _StoryBannerPlaceholder extends StatelessWidget {
  const _StoryBannerPlaceholder({
    required this.height,
    this.loading = false,
  });

  final double height;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ColoredBox(
        color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
        child: Center(
          child: loading
              ? CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary,
                )
              : Icon(
                  Icons.image,
                  size: 40,
                  color: isDark ? Colors.grey[600] : Colors.grey[500],
                ),
        ),
      ),
    );
  }
}
