import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../map/map_ride_info.dart';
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
  });

  final MapRideInfo ride;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;
  final String? routeColor;
  final List<List<double>> preview;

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
      'elevation_m': ride.elevationM,
      'min_lat': minLat,
      'max_lat': maxLat,
      'min_lng': minLng,
      'max_lng': maxLng,
      'story_id': ride.storyId,
      'story_title': ride.storyTitle,
      'route_color': routeColor,
      'preview': preview,
    };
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

  static const mapWidthFraction = 2 / 5;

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
    final stats = [
      if (ride.distanceLabel != null) ride.distanceLabel!,
      if (ride.durationLabel != null) ride.durationLabel!,
      if (ride.elevationLabel != null) ride.elevationLabel!,
    ];
    final titleColor = textColor ?? MapChromeTheme.brownText;
    final metaColor =
        textSecondaryColor ?? MapChromeTheme.brownText.withValues(alpha: 0.7);
    final statsColor = textColor != null
        ? AppTheme.darkGreen
        : MapChromeTheme.leather;
    final inner = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onView,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 330.0;
            return Stack(
              children: [
                if (item.preview.length >= 2)
                  Positioned(
                    top: 0,
                    right: 0,
                    bottom: 0,
                    width: cardWidth * RideListTile.mapWidthFraction,
                    child: RideRouteMiniMap(
                      points: item.preview,
                      colorHex: item.routeColor,
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    onToggleSelect != null ? 10 : 16,
                    12,
                    12,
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
                              storyTitle: showStory && ride.hasCollection
                                  ? ride.storyTitle
                                  : null,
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
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      Text(
                                        stats.join('  ·  '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: statsColor,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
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
        ),
      ),
    );
    return Padding(
      padding: padding,
      child: cardColor != null
          ? Card(
              elevation: 2,
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              color: cardColor,
              child: inner,
            )
          : DecoratedBox(
              decoration: MapChromeDecorations.parchmentPanel(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Material(type: MaterialType.transparency, child: inner),
              ),
            ),
    );
  }
}
