import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../rides/ride_catalog_store.dart';
import '../rides/ride_list_tile.dart';
import '../stories/story_detail_page.dart';
import 'map_ride_info.dart';

/// Ride card shown when a line is selected on the map.
///
/// Same card as the rides list, narrower so it clears the map buttons, and
/// without the route contour. Cover media uses the same square cutout.
class ActivityInfoOverlay extends StatelessWidget {
  const ActivityInfoOverlay({super.key, required this.ride, this.onOpen});

  final MapRideInfo ride;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 76,
      bottom: MapChromeInsets.fabBottom(context),
      child: RideListTile(
        item: overlayRideItem(ride),
        padding: EdgeInsets.zero,
        onView: onOpen ?? () {},
        onStoryTap: ride.hasCollection
            ? () => StoryDetailRequest.show(ride.storyId!)
            : null,
      ),
    );
  }
}

/// List-card payload for a map selection, including cover media.
ActivityListItem overlayRideItem(MapRideInfo ride) {
  ActivityListItem? catalog;
  for (final item in RideCatalogStore.instance.list.items) {
    if (item.ride.id != ride.id) continue;
    catalog = item;
    break;
  }
  return ActivityListItem(
    ride: ride,
    routeColor: catalog?.routeColor,
    mediaKind: ride.mediaKind ?? catalog?.mediaKind,
    mediaUrl: ride.mediaUrl ?? catalog?.mediaUrl,
  );
}
