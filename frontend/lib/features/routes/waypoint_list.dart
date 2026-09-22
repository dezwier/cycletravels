import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';
import 'waypoint_insert.dart';

/// Read-only Start / Via / End list.
class WaypointList extends StatelessWidget {
  const WaypointList({super.key, required this.waypoints});

  final List<RouteWaypoint> waypoints;

  @override
  Widget build(BuildContext context) {
    if (waypoints.isEmpty) {
      return const Text(
        'No waypoints',
        style: TextStyle(color: MapChromeTheme.labelMuted, fontSize: 13),
      );
    }
    return Column(
      children: [
        for (var index = 0; index < waypoints.length; index++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 12,
              backgroundColor: MapChromeTheme.leather.withValues(alpha: 0.12),
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: MapChromeTheme.leather,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            title: Text(
              waypointLabel(index, waypoints.length),
              style: const TextStyle(
                color: MapChromeTheme.brownText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${waypoints[index].lat.toStringAsFixed(5)}, ${waypoints[index].lng.toStringAsFixed(5)}',
              style: const TextStyle(
                color: MapChromeTheme.labelMuted,
                fontSize: 11,
              ),
            ),
          ),
      ],
    );
  }
}
