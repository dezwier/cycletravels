import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../shared/widgets/pulse_placeholder.dart';

class StoryImageCache {
  StoryImageCache._();

  static const stalePeriod = Duration(days: 30);

  static final CacheManager instance = CacheManager(
    Config('storyImages', stalePeriod: stalePeriod, maxNrOfCacheObjects: 200),
  );
}

class StoryCachedImage extends StatelessWidget {
  const StoryCachedImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.errorWidget,
    this.placeholder,
  });

  final String imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final Widget Function(BuildContext context, String url, Object error)?
  errorWidget;
  final Widget Function(BuildContext context, String url)? placeholder;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: StoryImageCache.instance,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      httpHeaders: const {'Accept': 'image/*'},
      errorWidget:
          errorWidget ??
          (context, url, error) => const PulsePlaceholder.image(),
      placeholder:
          placeholder ?? (context, url) => const PulsePlaceholder.image(),
    );
  }
}
