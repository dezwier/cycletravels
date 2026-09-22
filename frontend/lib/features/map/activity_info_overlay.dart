import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../rides/ride_route_preview.dart';
import '../rides/ride_title_line.dart';
import '../stories/story_detail_page.dart';
import 'map_ride_info.dart';

/// Compact card shown when a ride line is selected on the map.
class ActivityInfoOverlay extends StatelessWidget {
  const ActivityInfoOverlay({
    super.key,
    required this.ride,
    this.preview = const [],
    this.routeColor,
    this.onOpen,
  });

  final MapRideInfo ride;
  final List<List<double>> preview;
  final String? routeColor;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final meta = ride.metaChips;
    final stats = ride.statChips;
    return Positioned(
      left: 16,
      right: 76,
      bottom: MapChromeInsets.fabBottom(context),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(14),
          child: DecoratedBox(
            decoration: MapChromeDecorations.parchmentPanel(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RideTitleLine(
                    title: ride.title,
                    storyTitle: ride.hasCollection ? ride.storyTitle : null,
                    onStoryTap: ride.hasCollection
                        ? () => showStoryDrawer(context, storyId: ride.storyId!)
                        : null,
                    titleStyle: const TextStyle(
                      color: MapChromeTheme.brownText,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (meta.isNotEmpty ||
                      stats.isNotEmpty ||
                      preview.length >= 2)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (meta.isNotEmpty)
                                  Text(
                                    meta.join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: MapChromeTheme.brownText
                                          .withValues(alpha: 0.7),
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
                          if (preview.length >= 2)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: RideRoutePreview(
                                points: preview,
                                colorHex: routeColor,
                              ),
                            ),
                        ],
                      ),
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
