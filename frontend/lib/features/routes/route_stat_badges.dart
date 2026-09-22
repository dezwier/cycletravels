import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';
import '../map/map_ride_info.dart';

/// Distance, time, gain, and loss row from the route builder overview.
class RouteStatBadges extends StatelessWidget {
  const RouteStatBadges({
    super.key,
    required this.distanceM,
    required this.durationS,
    required this.elevationM,
    required this.elevationLossM,
  });

  static const double rowHeight = 44;

  final double? distanceM;
  final int? durationS;
  final double? elevationM;
  final double? elevationLossM;

  @override
  Widget build(BuildContext context) {
    final ride = MapRideInfo(
      id: 'stats',
      distanceM: distanceM,
      durationS: durationS,
      elevationM: elevationM,
    );
    final loss = elevationLossM;
    return SizedBox(
      height: rowHeight,
      child: Row(
        children: [
          _StatBadge(
            icon: Icons.straighten_rounded,
            label: 'Distance',
            value: ride.distanceLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.schedule_rounded,
            label: 'Time',
            value: ride.durationLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.trending_up_rounded,
            label: 'Gain',
            value: ride.elevationLabel ?? '—',
          ),
          const SizedBox(width: 6),
          _StatBadge(
            icon: Icons.trending_down_rounded,
            label: 'Loss',
            value: loss != null && loss > 0 ? '${loss.round()} m' : '—',
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: MapChromeTheme.leather.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MapChromeTheme.parchmentEdge),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 13, color: MapChromeTheme.leather),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: MapChromeTheme.brownText.withValues(alpha: 0.65),
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: MapChromeTheme.leather,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
