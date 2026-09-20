import 'package:flutter/material.dart';

import '../map/map_ride_info.dart';
import '../../core/themes/app_theme.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';

class ActivityListItem {
  const ActivityListItem({
    required this.ride,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
  });

  final MapRideInfo ride;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;

  bool get hasBounds =>
      minLat != null && maxLat != null && minLng != null && maxLng != null;

  factory ActivityListItem.fromJson(Map<String, dynamic> json) {
    return ActivityListItem(
      ride: MapRideInfo.fromProperties(Map<String, Object?>.from(json)),
      minLat: _asDouble(json['min_lat']),
      maxLat: _asDouble(json['max_lat']),
      minLng: _asDouble(json['min_lng']),
      maxLng: _asDouble(json['max_lng']),
    );
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value');
  }
}

class RideListTile extends StatelessWidget {
  const RideListTile({
    super.key,
    required this.item,
    required this.onView,
    this.selected = false,
    this.onToggleSelect,
  });

  final ActivityListItem item;
  final VoidCallback onView;
  final bool selected;
  final VoidCallback? onToggleSelect;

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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: DecoratedBox(
        decoration: MapChromeDecorations.parchmentPanel(
          borderRadius: BorderRadius.circular(14),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onToggleSelect,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (onToggleSelect != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 4),
                      child: Checkbox(
                        value: selected,
                        onChanged: (_) => onToggleSelect?.call(),
                        activeColor: AppTheme.darkGreen,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ride.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: MapChromeTheme.brownText,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            meta.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: MapChromeTheme.brownText.withValues(
                                alpha: 0.7,
                              ),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (stats.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            stats.join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: MapChromeTheme.leather,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: onView,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.darkGreen,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('View'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
