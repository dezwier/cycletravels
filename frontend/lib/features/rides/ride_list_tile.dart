import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'ride_media_stage.dart';
import 'ride_media_store.dart';
import 'ride_route_preview.dart';
import 'ride_title_line.dart';

part 'ride_card_still.dart';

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

  /// Map width, flush with the right edge of the card.
  static const sideWidthFraction = 1 / 2;

  /// Extra map to the east, so the route sits a little left of center.
  static const routeEastPad = 0.25;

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
                    ? cardWidth * RideListTile.sideWidthFraction
                    : showMedia
                    ? RideMediaStage.squareSize + 8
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
                        width: cardWidth * RideListTile.sideWidthFraction,
                        child: RideRouteMiniMap(
                          points: item.preview,
                          colorHex: item.routeColor,
                          activityId: item.ride.id,
                          eastPadFraction: RideListTile.routeEastPad,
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
                                  badgeBelow: true,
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
                    if (showMedia)
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: _RideMediaCutout(
                              activityId: item.ride.id,
                              media: media,
                            ),
                          ),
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

class _RideMediaCutout extends StatelessWidget {
  const _RideMediaCutout({required this.activityId, required this.media});

  final String activityId;
  final RideCardMedia media;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight;
        final side = available.isFinite
            ? available.clamp(0.0, RideMediaStage.squareSize)
            : RideMediaStage.squareSize;
        return Container(
          key: RideListTile.mediaKey,
          width: side,
          height: side,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(RideMediaStage.squareRadius),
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
            child: RideCardMediaPane(activityId: activityId, media: media),
          ),
        );
      },
    );
  }
}

class RideCardMediaPane extends StatelessWidget {
  const RideCardMediaPane({
    super.key,
    required this.media,
    this.activityId = '',
  });

  final RideCardMedia media;
  final String activityId;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(child: _still());
  }

  Widget _still() {
    if (media.video) {
      if (!media.hasFrameSource) {
        return const ColoredBox(color: Color(0xFF2A2A2A));
      }
      return _VideoStill(
        activityId: activityId,
        url: media.url,
        filePath: media.filePath,
      );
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
