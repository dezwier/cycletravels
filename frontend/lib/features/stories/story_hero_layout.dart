import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'story_image_cache.dart';

/// Landscape banner and a map card sized so the story route fits with inset.
class StoryHeroLayout {
  static const double landscapeRatio = 16 / 9;
  static const double cardEdgeInset = 16;
  static const double mapRouteInset = 20;
  static const double minMapHeight = 160;
  static const double maxMapHeightPerWidth = 1.25;

  static double bannerHeight({
    required double width,
    required bool hasImage,
  }) {
    if (!hasImage) return 0;
    final safeWidth = width < 1 ? 1.0 : width;
    return safeWidth / landscapeRatio;
  }

  /// Widget height that lets [cameraForCoordinatesPadding] put [mapRouteInset]
  /// around a route whose mercator aspect is [mercatorAspect] (height / width).
  static double mapHeightFor({
    required double mapWidth,
    required double mercatorAspect,
    double inset = mapRouteInset,
  }) {
    final innerW = (mapWidth - 2 * inset).clamp(1.0, double.infinity);
    final aspect = mercatorAspect.isFinite && mercatorAspect > 0
        ? mercatorAspect
        : 1.0;
    final height = innerW * aspect + 2 * inset;
    final maxH = math.max(minMapHeight, mapWidth * maxMapHeightPerWidth);
    return height.clamp(minMapHeight, maxH);
  }

  static double mercatorAspect({
    required double minLng,
    required double minLat,
    required double maxLng,
    required double maxLat,
  }) {
    final dx = (maxLng - minLng).abs() * math.pi / 180.0;
    final dy = (mercatorY(maxLat) - mercatorY(minLat)).abs();
    if (dx < 1e-12) return 1;
    return dy / dx;
  }

  static double mercatorY(double lat) {
    final latRad = (lat.clamp(-85.0, 85.0)) * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4 + latRad / 2));
  }
}

class StoryBannerImage extends StatefulWidget {
  const StoryBannerImage({
    super.key,
    required this.height,
    this.imageUrl,
    this.title = '',
    this.subtitle = '',
    this.showOwnerActions = false,
    this.isDeleting = false,
    this.onEdit,
    this.onDelete,
  });

  final String? imageUrl;
  final double height;
  final String title;
  final String subtitle;
  final bool showOwnerActions;
  final bool isDeleting;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  State<StoryBannerImage> createState() => _StoryBannerImageState();
}

class _StoryBannerImageState extends State<StoryBannerImage> {
  bool _actionsVisible = false;

  void _toggleActions({required bool visible}) {
    if (_actionsVisible == visible) return;
    setState(() => _actionsVisible = visible);
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.imageUrl;
    return GestureDetector(
      onLongPress: widget.showOwnerActions && !widget.isDeleting
          ? () => _toggleActions(visible: true)
          : null,
      onTap: _actionsVisible ? () => _toggleActions(visible: false) : null,
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: imageUrl == null
                  ? _StoryBannerPlaceholder(height: widget.height)
                  : StoryCachedImage(
                      imageUrl: imageUrl,
                      width: double.infinity,
                      height: widget.height,
                      errorWidget: (context, url, error) =>
                          _StoryBannerPlaceholder(height: widget.height),
                      placeholder: (context, url) => _StoryBannerPlaceholder(
                        height: widget.height,
                        loading: true,
                      ),
                    ),
            ),
            if (widget.title.isNotEmpty || widget.subtitle.isNotEmpty)
              _BannerTitleScrim(title: widget.title, subtitle: widget.subtitle),
            if (widget.showOwnerActions)
              Positioned(
                top: 12,
                right: 12,
                child: IgnorePointer(
                  ignoring: !_actionsVisible && !widget.isDeleting,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: (_actionsVisible || widget.isDeleting) ? 1 : 0,
                    child: widget.isDeleting
                        ? const SizedBox(
                            width: 36,
                            height: 36,
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _BannerIconButton(
                                icon: Icons.edit_outlined,
                                tooltip: 'Edit story',
                                onPressed: widget.onEdit,
                              ),
                              const SizedBox(width: 8),
                              _BannerIconButton(
                                icon: Icons.delete_outline,
                                tooltip: 'Delete story',
                                color: const Color(0xFFFF8A80),
                                onPressed: widget.onDelete,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BannerTitleScrim extends StatelessWidget {
  const _BannerTitleScrim({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Positioned(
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
            stops: [0.0, 0.42, 0.72, 1.0],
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
            padding: const EdgeInsets.fromLTRB(16, 36, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title.isNotEmpty)
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      shadows: [
                        Shadow(color: Color(0x66000000), blurRadius: 6),
                      ],
                    ),
                  ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xE6FFFFFF),
                      fontSize: 13,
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
    );
  }
}

class _BannerIconButton extends StatelessWidget {
  const _BannerIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final Color? color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x99000000),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, color: color ?? Colors.white, size: 20),
        tooltip: tooltip,
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _StoryBannerPlaceholder extends StatelessWidget {
  const _StoryBannerPlaceholder({required this.height, this.loading = false});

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
