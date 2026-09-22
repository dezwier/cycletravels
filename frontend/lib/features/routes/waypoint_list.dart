import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/widgets/detail_screen_style.dart';
import 'waypoint_insert.dart';

/// Read-only Start / Via / End list.
class WaypointList extends StatelessWidget {
  const WaypointList({super.key, required this.waypoints});

  final List<RouteWaypoint> waypoints;

  @override
  Widget build(BuildContext context) {
    final text = DetailScreenPalette.textColor(context);
    final secondary = DetailScreenPalette.textSecondaryColor(context);
    if (waypoints.isEmpty) {
      return Text(
        'No waypoints',
        style: TextStyle(color: secondary, fontSize: 13),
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
              backgroundColor: AppTheme.darkGreen.withValues(alpha: 0.12),
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: AppTheme.darkGreen,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            title: Text(
              waypointLabel(index, waypoints.length),
              style: TextStyle(
                color: text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${waypoints[index].lat.toStringAsFixed(5)}, ${waypoints[index].lng.toStringAsFixed(5)}',
              style: TextStyle(color: secondary, fontSize: 11),
            ),
          ),
      ],
    );
  }
}
