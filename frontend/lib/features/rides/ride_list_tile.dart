import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/cache/app_cache.dart';
import '../../shared/services/activity_media_api_service.dart';
import '../../shared/services/base_api_service.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/map_ride_info.dart';
import 'ride_media.dart';
import 'ride_media_store.dart';
import 'ride_route_preview.dart';
import 'ride_title_line.dart';

class ActivityListItem {
  const ActivityListItem({
    required this.ride,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
    this.routeColor,
    this.preview = const [],
    this.mediaKind,
    this.mediaUrl,
  });

  final MapRideInfo ride;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;
  final String? routeColor;
  final List<List<double>> preview;
  final String? mediaKind;
  final String? mediaUrl;

  bool get hasBounds =>
      minLat != null && maxLat != null && minLng != null && maxLng != null;

  static int compareOldestFirst(ActivityListItem a, ActivityListItem b) {
    final aAt = a.ride.startedAt;
    final bAt = b.ride.startedAt;
    if (aAt == null && bAt == null) return a.ride.id.compareTo(b.ride.id);
    if (aAt == null) return 1;
    if (bAt == null) return -1;
    final byDate = aAt.compareTo(bAt);
    if (byDate != 0) return byDate;
    return a.ride.id.compareTo(b.ride.id);
  }

  factory ActivityListItem.fromJson(Map<String, dynamic> json) {
    return ActivityListItem(
      ride: MapRideInfo.fromProperties(Map<String, Object?>.from(json)),
      minLat: _asDouble(json['min_lat']),
      maxLat: _asDouble(json['max_lat']),
      minLng: _asDouble(json['min_lng']),
      maxLng: _asDouble(json['max_lng']),
      routeColor: (json['route_color'] as String?)?.trim(),
      preview: _asPreview(json['preview']),
      mediaKind: _mediaField(json['media'], 'kind'),
      mediaUrl: _mediaField(json['media'], 'url'),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': ride.id,
      'name': ride.name,
      'provider': ride.provider,
      'sport_type': ride.sportType,
      'started_at': ride.startedAt?.toUtc().toIso8601String(),
      'distance_m': ride.distanceM,
      'duration_s': ride.durationS,
      'elapsed_s': ride.elapsedS,
      'elevation_m': ride.elevationM,
      'min_lat': minLat,
      'max_lat': maxLat,
      'min_lng': minLng,
      'max_lng': maxLng,
      'story_id': ride.storyId,
      'story_title': ride.storyTitle,
      'route_color': routeColor,
      'preview': preview,
      if (mediaKind != null)
        'media': {'kind': mediaKind, if (mediaUrl != null) 'url': mediaUrl},
    };
  }

  static String? _mediaField(Object? raw, String key) {
    if (raw is! Map) return null;
    final value = raw[key];
    if (value is! String) return null;
    final text = value.trim();
    if (text.isEmpty) return null;
    return text;
  }

  static List<List<double>> _asPreview(Object? raw) {
    if (raw is! List) return const [];
    final points = <List<double>>[];
    for (final item in raw) {
      if (item is! List || item.length < 2) continue;
      final lng = _asDouble(item[0]);
      final lat = _asDouble(item[1]);
      if (lng == null || lat == null) continue;
      points.add([lng, lat]);
    }
    return points;
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value');
  }
}

/// Opens a ride on the main map from another surface (rides list, etc.).
class RideViewRequest {
  static final ValueNotifier<int> tick = ValueNotifier(0);
  static ActivityListItem? item;

  static void show(ActivityListItem value) {
    item = value;
    tick.value++;
  }
}

class RouteViewRequest {
  static final ValueNotifier<int> tick = ValueNotifier(0);
  static ActivityListItem? item;

  static void show(ActivityListItem value) {
    item = value;
    tick.value++;
  }
}

/// Opens the full-screen ride or route detail.
class TrackDetailRequest {
  static final ValueNotifier<int> tick = ValueNotifier(0);
  static ActivityListItem? item;
  static bool isRoute = false;

  static void show(ActivityListItem value, {required bool isRoute}) {
    item = value;
    TrackDetailRequest.isRoute = isRoute;
    tick.value++;
  }
}

class RideListTile extends StatelessWidget {
  const RideListTile({
    super.key,
    required this.item,
    required this.onView,
    this.selected = false,
    this.onToggleSelect,
    this.index,
    this.showStory = true,
    this.onStoryTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    this.cardColor,
    this.textColor,
    this.textSecondaryColor,
  });

  /// Map width when the ride has no media.
  static const sideWidthFraction = 1 / 3;

  /// Map plus media, as a fraction of the card.
  static const bothWidthFraction = 1 / 2;

  /// Media width divided by the card height. Portrait, on the far right.
  static const mediaAspect = 3 / 4;

  static const mediaKey = ValueKey('ride-card-media');

  final ActivityListItem item;
  final VoidCallback onView;
  final bool selected;
  final VoidCallback? onToggleSelect;
  final int? index;
  final bool showStory;
  final VoidCallback? onStoryTap;
  final EdgeInsetsGeometry padding;
  final Color? cardColor;
  final Color? textColor;
  final Color? textSecondaryColor;

  @override
  Widget build(BuildContext context) {
    final ride = item.ride;
    final meta = [
      if (ride.dateTimeLabel != null) ride.dateTimeLabel!,
      if (ride.sportLabel != null) ride.sportLabel!,
    ];
    final stats = <(IconData, String)>[
      if (ride.distanceLabel != null)
        (Icons.directions_bike, ride.distanceLabel!),
      if (ride.durationLabel != null) (Icons.schedule, ride.durationLabel!),
      if (ride.elevationLabel != null) (Icons.terrain, ride.elevationLabel!),
    ];
    final titleColor = textColor ?? DetailScreenPalette.textColor(context);
    final metaColor =
        textSecondaryColor ?? DetailScreenPalette.textSecondaryColor(context);
    final statsColor = AppTheme.darkGreen;
    final inner = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onView,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 330.0;
            return ListenableBuilder(
              listenable: RideMediaStore.instance,
              builder: (context, _) {
                final media = rideCardMediaFor(item);
                final showMap = item.preview.length >= 2;
                final showMedia = media != null;
                final strip = showMap
                    ? cardWidth *
                          (showMedia
                              ? RideListTile.bothWidthFraction
                              : RideListTile.sideWidthFraction)
                    : 0.0;
                const textEdge = 12.0;
                final detailRight = strip > textEdge ? strip - textEdge : 0.0;
                return Stack(
                  children: [
                    if (showMap)
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        width:
                            cardWidth *
                            (showMedia
                                ? RideListTile.bothWidthFraction
                                : RideListTile.sideWidthFraction),
                        child: _RideCardArt(
                          points: item.preview,
                          colorHex: item.routeColor,
                          media: media,
                        ),
                      )
                    else if (media != null)
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        child: AspectRatio(
                          aspectRatio: RideListTile.mediaAspect,
                          child: RideCardMediaPane(
                            key: RideListTile.mediaKey,
                            media: media,
                          ),
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        onToggleSelect != null ? 10 : 16,
                        12,
                        textEdge,
                        10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (onToggleSelect != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: SizedBox(
                                width: 28,
                                height: 28,
                                child: Checkbox(
                                  value: selected,
                                  onChanged: (_) => onToggleSelect?.call(),
                                  side: BorderSide(
                                    color: MapChromeTheme.brownText.withValues(
                                      alpha: 0.32,
                                    ),
                                    width: 1.4,
                                  ),
                                  fillColor: WidgetStateProperty.resolveWith((
                                    states,
                                  ) {
                                    if (states.contains(WidgetState.selected)) {
                                      return MapChromeTheme.leather.withValues(
                                        alpha: 0.45,
                                      );
                                    }
                                    return Colors.transparent;
                                  }),
                                  checkColor: MapChromeTheme.parchment,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RideTitleLine(
                                  title: ride.title,
                                  index: index,
                                  ellipsisAfter: 20,
                                  storyTitle: showStory && ride.hasCollection
                                      ? ride.storyTitle
                                      : null,
                                  storyColor: item.routeColor,
                                  onStoryTap: showStory && ride.hasCollection
                                      ? onStoryTap
                                      : null,
                                  titleStyle: TextStyle(
                                    color: titleColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                  ),
                                ),
                                if (meta.isNotEmpty || stats.isNotEmpty)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: 4,
                                      right: detailRight,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (meta.isNotEmpty)
                                          Text(
                                            meta.join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: metaColor,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        if (stats.isNotEmpty) ...[
                                          if (meta.isNotEmpty)
                                            const SizedBox(height: 6),
                                          _StatRow(
                                            stats: stats,
                                            color: statsColor,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
    return Padding(
      padding: padding,
      child: AppCard(
        color: cardColor,
        clipBehavior: Clip.antiAlias,
        child: inner,
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.stats, required this.color});

  final List<(IconData, String)> stats;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final stat in stats)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(stat.$1, size: 13, color: color),
              const SizedBox(width: 3),
              Text(
                stat.$2,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Cover still for a ride card: a photo, or a paused frame from a video.
class RideCardMedia {
  const RideCardMedia.file(this.filePath) : url = null, video = false;

  const RideCardMedia.network(this.url) : filePath = null, video = false;

  const RideCardMedia.video({this.url, this.filePath}) : video = true;

  final String? filePath;
  final String? url;
  final bool video;

  bool get hasFrameSource {
    final path = filePath;
    if (path != null && path.isNotEmpty) return true;
    final remote = url;
    return remote != null && remote.isNotEmpty;
  }

  static RideCardMedia? fromRecord(RideMediaRecord record) {
    final local = record.isVideo ? null : record.localPath;
    if (local != null && File(local).existsSync()) {
      return RideCardMedia.file(local);
    }
    final thumb = record.thumbPath;
    if (thumb != null && File(thumb).existsSync()) {
      return RideCardMedia.file(thumb);
    }
    final url = record.url;
    if (!record.isVideo && url != null && url.isNotEmpty) {
      return RideCardMedia.network(url);
    }
    if (!record.isVideo) return null;
    final videoPath = record.localPath;
    if (videoPath != null && File(videoPath).existsSync()) {
      return RideCardMedia.video(filePath: videoPath);
    }
    if (url != null && url.isNotEmpty) return RideCardMedia.video(url: url);
    return null;
  }

  static RideCardMedia? fromListItem(ActivityListItem item) {
    final url = item.mediaUrl?.trim();
    final hasUrl = url != null && url.isNotEmpty;
    if (item.mediaKind == 'video') {
      if (!hasUrl) return const RideCardMedia.video();
      return RideCardMedia.video(url: url);
    }
    if (hasUrl) return RideCardMedia.network(url);
    return null;
  }
}

RideCardMedia? rideCardMediaFor(ActivityListItem item) {
  final store = RideMediaStore.instance;
  if (store.hasSnapshot(item.ride.id)) {
    RideCardMedia? video;
    for (final record in store.forActivity(item.ride.id)) {
      final media = RideCardMedia.fromRecord(record);
      if (media == null) continue;
      if (!media.video) return media;
      video ??= media;
    }
    return video;
  }
  return RideCardMedia.fromListItem(item);
}

class _RideCardArt extends StatelessWidget {
  const _RideCardArt({
    required this.points,
    required this.colorHex,
    required this.media,
  });

  final List<List<double>> points;
  final String? colorHex;
  final RideCardMedia? media;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final strip = constraints.maxWidth;
        final height = constraints.maxHeight;
        final imageWidth = media == null
            ? 0.0
            : (height * RideListTile.mediaAspect).clamp(0.0, strip);
        final overlap = imageWidth * RidePreviewFade.opaqueStop;
        final routeWidth = (strip - imageWidth).clamp(0.0, strip);
        final mapWidth = routeWidth + overlap;
        final eastPad = routeWidth <= 1 ? 0.0 : overlap / routeWidth;
        return Stack(
          children: [
            if (points.length >= 2)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: mapWidth,
                child: RideRouteMiniMap(
                  points: points,
                  colorHex: colorHex,
                  eastPadFraction: eastPad,
                ),
              ),
            if (media != null && imageWidth > 0)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: imageWidth,
                child: RideCardMediaPane(
                  key: RideListTile.mediaKey,
                  media: media!,
                ),
              ),
          ],
        );
      },
    );
  }
}

class RideCardMediaPane extends StatelessWidget {
  const RideCardMediaPane({super.key, required this.media});

  final RideCardMedia media;

  @override
  Widget build(BuildContext context) {
    return RidePreviewFade(child: SizedBox.expand(child: _still()));
  }

  Widget _still() {
    if (media.video) {
      if (!media.hasFrameSource) {
        return const ColoredBox(color: Color(0xFF2A2A2A));
      }
      return _VideoStill(url: media.url, filePath: media.filePath);
    }
    final path = media.filePath;
    if (path != null) {
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    final url = media.url;
    if (url != null && url.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: absoluteMediaUrl(url),
        cacheManager: AppCache.instance.images,
        httpHeaders: BaseApiService.authHeaders(),
        fit: BoxFit.cover,
        fadeInDuration: Duration.zero,
        placeholder: (_, _) => const PulsePlaceholder.image(),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Paused frame from a ride video, used as the card cover.
class _VideoStill extends StatefulWidget {
  const _VideoStill({this.url, this.filePath});

  final String? url;
  final String? filePath;

  @override
  State<_VideoStill> createState() => _VideoStillState();
}

class _VideoStillState extends State<_VideoStill> {
  VideoPlayerController? _controller;
  var _ready = false;
  var _token = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _VideoStill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.filePath != widget.filePath) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _token++;
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ++_token;
    final previous = _controller;
    _controller = null;
    _ready = false;
    await previous?.dispose();
    if (!mounted || token != _token) return;
    final controller = _open();
    if (controller == null) return;
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.pause();
      final duration = controller.value.duration;
      if (duration > const Duration(milliseconds: 500)) {
        await controller.seekTo(const Duration(milliseconds: 400));
        await controller.pause();
      }
      if (!mounted || token != _token) {
        await _drop(controller);
        return;
      }
      setState(() => _ready = true);
    } catch (_) {
      await _drop(controller);
      if (!mounted || token != _token) return;
      setState(() => _ready = false);
    }
  }

  Future<void> _drop(VideoPlayerController controller) async {
    if (_controller != controller) return;
    _controller = null;
    await controller.dispose();
  }

  VideoPlayerController? _open() {
    final path = widget.filePath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return VideoPlayerController.file(File(path));
    }
    final url = widget.url;
    if (url == null || url.isEmpty) return null;
    return VideoPlayerController.networkUrl(
      Uri.parse(absoluteMediaUrl(url)),
      httpHeaders: BaseApiService.authHeaders(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_ready || controller == null || !controller.value.isInitialized) {
      return const PulsePlaceholder.image();
    }
    final size = controller.value.size;
    if (size.width <= 0 || size.height <= 0) {
      return const PulsePlaceholder.image();
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: VideoPlayer(controller),
      ),
    );
  }
}
