import 'package:flutter/material.dart';

import '../../shared/widgets/detail_screen_style.dart';
import 'waypoint_insert.dart';

/// Read-only Start / Via / End list.
class WaypointList extends StatelessWidget {
  const WaypointList({
    super.key,
    required this.waypoints,
    this.selectedIndex,
    this.onTap,
  });

  final List<RouteWaypoint> waypoints;
  final int? selectedIndex;
  final ValueChanged<int>? onTap;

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
            selected: selectedIndex == index,
            selectedTileColor: text.withValues(alpha: 0.06),
            onTap: onTap == null ? null : () => onTap!(index),
            leading: _WaypointBadge(
              index: index,
              total: waypoints.length,
              color: text,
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

class _WaypointBadge extends StatelessWidget {
  const _WaypointBadge({
    required this.index,
    required this.total,
    required this.color,
  });

  final int index;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final number = waypointBadgeLabel(index, total);
    final icon = index <= 0
        ? Icons.flag_rounded
        : (total > 1 && index == total - 1)
        ? Icons.sports_score_rounded
        : null;
    return SizedBox(
      width: 28,
      child: Center(
        child: number != null
            ? Text(
                number,
                style: TextStyle(
                  color: color.withValues(alpha: 0.7),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(icon ?? Icons.flag_rounded, size: 18, color: color),
      ),
    );
  }
}
