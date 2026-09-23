import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../rides/ride_list_tile.dart';
import '../stories/story_detail_page.dart';
import 'map_ride_info.dart';

/// Ride card shown when a line is selected on the map.
///
/// Same card as the rides list, narrower so it clears the map buttons, and
/// without the route contour.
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
        item: ActivityListItem(ride: ride),
        padding: EdgeInsets.zero,
        onView: onOpen ?? () {},
        onStoryTap: ride.hasCollection
            ? () => StoryDetailRequest.show(ride.storyId!)
            : null,
      ),
    );
  }
}
