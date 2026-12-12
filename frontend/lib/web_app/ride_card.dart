import 'package:flutter/material.dart';

import '../core/themes/app_theme.dart';
import '../features/map/map_ride_info.dart';

/// The ride chosen on the map: name, date, travel and its numbers.
class RideCard extends StatelessWidget {
  const RideCard({
    super.key,
    required this.ride,
    required this.onClose,
    this.onTravel,
  });

  final MapRideInfo ride;
  final VoidCallback onClose;

  /// Shows the ride's travel; null when it has none.
  final VoidCallback? onTravel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = [
      if (ride.distanceLabel != null) (Icons.straighten, ride.distanceLabel!),
      if (ride.durationLabel != null) (Icons.timer_outlined, ride.durationLabel!),
      if (ride.elevationLabel != null) (Icons.terrain, ride.elevationLabel!),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.cardFill(context),
          borderRadius: AppTheme.cardRadius,
          boxShadow: AppTheme.cardShadows(context),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ride.title,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(onPressed: onClose, icon: const Icon(Icons.close), tooltip: 'Close'),
                ],
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (ride.dateTimeLabel != null) Text(ride.dateTimeLabel!, style: theme.textTheme.bodySmall),
                  if (ride.hasCollection)
                    ActionChip(
                      avatar: const Icon(Icons.route, size: 16),
                      label: Text(ride.storyTitle!),
                      onPressed: onTravel,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (stats.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 18,
                  runSpacing: 6,
                  children: [
                    for (final (icon, label) in stats)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 18, color: AppTheme.darkGreen),
                          const SizedBox(width: 4),
                          Text(label),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
