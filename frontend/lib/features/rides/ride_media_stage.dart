import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:video_player/video_player.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/base_api_service.dart';
import '../../shell/map_chrome_insets.dart';
import '../../theme/map_chrome_theme.dart';
import 'ride_media.dart';
import 'ride_route_preview.dart';

/// Map/media swap above the ride drawer: a square preview, or a swipe carousel.
class RideMediaStage extends StatefulWidget {
  const RideMediaStage({
    super.key,
    required this.items,
    required this.showMedia,
    required this.sheetHeight,
    required this.line,
    required this.onToggle,
    this.colorHex,
  });

  final List<RideMediaRecord> items;
  final bool showMedia;
  final double sheetHeight;
  final List<List<double>> line;
  final String? colorHex;
  final VoidCallback onToggle;

  static const double squareSize = 96;
  static const double squareRadius = 10;
  static const double squareBorder = 2;

  @override
  State<RideMediaStage> createState() => _RideMediaStageState();
}

class _RideMediaStageState extends State<RideMediaStage> {
  final PageController _page = PageController();
  int _index = 0;
  VideoPlayerController? _video;
  String? _videoId;
  int _videoToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_syncVideo());
    });
  }

  @override
  void didUpdateWidget(covariant RideMediaStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final last = widget.items.isEmpty ? 0 : widget.items.length - 1;
    if (_index > last) _index = last;
    final previous = _idAt(oldWidget.items, _index);
    final current = _idAt(widget.items, _index);
    if (widget.showMedia != oldWidget.showMedia || previous != current) {
      unawaited(_syncVideo());
    }
  }

  @override
  void dispose() {
    _videoToken++;
    _video?.dispose();
    _page.dispose();
    super.dispose();
  }

  String? _idAt(List<RideMediaRecord> items, int index) {
    if (items.isEmpty) return null;
    final safe = index.clamp(0, items.length - 1);
    return items[safe].id;
  }

  Future<void> _syncVideo() async {
    final token = ++_videoToken;
    if (!widget.showMedia || widget.items.isEmpty) {
      await _stopVideo();
      return;
    }
    final item = widget.items[_index.clamp(0, widget.items.length - 1)];
    if (!item.isVideo) {
      await _stopVideo();
      return;
    }
    if (_videoId == item.id && _video != null) {
      if (!_video!.value.isPlaying) await _video!.play();
      return;
    }
    await _stopVideo();
    final controller = _controllerFor(item);
    if (controller == null || !mounted || token != _videoToken) return;
    _video = controller;
    _videoId = item.id;
    try {
      await controller.initialize();
      if (!mounted || token != _videoToken) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.play();
      if (mounted) setState(() {});
    } catch (_) {
      await controller.dispose();
      if (_video == controller) {
        _video = null;
        _videoId = null;
      }
    }
  }

  VideoPlayerController? _controllerFor(RideMediaRecord item) {
    final local = item.localPath;
    if (local != null && File(local).existsSync()) {
      return VideoPlayerController.file(File(local));
    }
    final url = item.url;
    if (url == null || url.isEmpty) return null;
    return VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: BaseApiService.authHeaders(),
    );
  }

  Future<void> _stopVideo() async {
    final controller = _video;
    _video = null;
    _videoId = null;
    if (controller == null) return;
    await controller.pause();
    await controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.expand();
    final first = widget.items.first;
    final uploading = widget.items.any((item) => item.pending && !item.failed);
    final failed = widget.items.any((item) => item.failed);
    return Stack(
      children: [
        if (widget.showMedia)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            bottom: widget.sheetHeight,
            child: ColoredBox(
              color: Colors.black,
              child: PageView.builder(
                key: const ValueKey('ride-media-carousel'),
                controller: _page,
                itemCount: widget.items.length,
                onPageChanged: (index) {
                  setState(() => _index = index);
                  unawaited(_syncVideo());
                },
                itemBuilder: (context, index) =>
                    _pageBody(widget.items[index], index),
              ),
            ),
          ),
        Positioned(
          top: MapChromeInsets.dismissTop(context),
          left: 12,
          child: GestureDetector(
            key: const ValueKey('ride-media-square'),
            onTap: widget.onToggle,
            child: Container(
              width: RideMediaStage.squareSize,
              height: RideMediaStage.squareSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  RideMediaStage.squareRadius,
                ),
                border: Border.all(
                  color: Colors.white,
                  width: RideMediaStage.squareBorder,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  RideMediaStage.squareRadius - RideMediaStage.squareBorder,
                ),
                child: widget.showMedia
                    ? RideMediaMapThumb(
                        key: const ValueKey('ride-media-map-thumb'),
                        line: widget.line,
                        colorHex: widget.colorHex,
                      )
                    : Stack(
                        key: const ValueKey('ride-media-preview'),
                        fit: StackFit.expand,
                        children: [
                          _still(first),
                          if (uploading)
                            const Positioned(
                              right: 6,
                              bottom: 6,
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          if (!uploading && failed)
                            const Positioned(
                              right: 4,
                              bottom: 4,
                              child: Icon(
                                Icons.error_outline,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
        if (widget.showMedia && widget.items.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.sheetHeight + 12,
            child: IgnorePointer(
              child: RideMediaDots(count: widget.items.length, index: _index),
            ),
          ),
      ],
    );
  }

  Widget _pageBody(RideMediaRecord item, int index) {
    final controller = _video;
    if (item.isVideo &&
        index == _index &&
        controller != null &&
        controller.value.isInitialized &&
        _videoId == item.id) {
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      );
    }
    return _still(item);
  }

  Widget _still(RideMediaRecord item) {
    final local = !item.isVideo ? item.localPath : item.thumbPath;
    if (local != null && File(local).existsSync()) {
      return Image.file(
        File(local),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const PulsePlaceholder.image(),
      );
    }
    final thumb = item.thumbPath;
    if (thumb != null && thumb != local && File(thumb).existsSync()) {
      return Image.file(
        File(thumb),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const PulsePlaceholder.image(),
      );
    }
    final url = item.url;
    if (!item.isVideo && url != null && url.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: url,
        httpHeaders: BaseApiService.authHeaders(),
        fit: BoxFit.cover,
        fadeInDuration: Duration.zero,
        placeholder: (_, _) => const PulsePlaceholder.image(),
        errorWidget: (_, _, _) => const PulsePlaceholder.image(),
      );
    }
    return const ColoredBox(
      color: Colors.black,
      child: Center(
        child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 42),
      ),
    );
  }
}

class RideMediaDots extends StatelessWidget {
  const RideMediaDots({super.key, required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          RideMediaDot(active: i == index),
        ],
      ],
    );
  }
}

class RideMediaDot extends StatelessWidget {
  const RideMediaDot({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: active ? 8 : 6,
      height: active ? 8 : 6,
      decoration: BoxDecoration(
        color: active ? Colors.white : Colors.white70,
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 2)],
      ),
    );
  }
}

class RideMediaMapThumb extends StatelessWidget {
  const RideMediaMapThumb({super.key, required this.line, this.colorHex});

  final List<List<double>> line;
  final String? colorHex;

  @override
  Widget build(BuildContext context) {
    final bounds = line.length < 2
        ? null
        : RoutePreviewBounds.fromPolylines([line], padFraction: 0.28);
    final url = bounds == null
        ? null
        : routePreviewStaticMapUrl(
            bounds: bounds,
            width: RideMediaStage.squareSize.round(),
            height: RideMediaStage.squareSize.round(),
            brightness: Theme.of(context).brightness,
          );
    return ColoredBox(
      color: MapChromeTheme.mapLandFor(Theme.of(context).brightness),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url != null)
            AppCachedImage(
              imageUrl: url,
              fit: BoxFit.cover,
              fadeInDuration: Duration.zero,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
              placeholder: (_, _) => const SizedBox.shrink(),
            ),
          if (line.length >= 2)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return RideRoutePreview(
                    points: line,
                    colorHex: colorHex,
                    paintWidth: constraints.maxWidth,
                    paintHeight: constraints.maxHeight,
                    mercator: true,
                    bounds: bounds,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
