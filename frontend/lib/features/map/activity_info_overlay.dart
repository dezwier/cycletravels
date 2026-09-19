import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'map_ride_info.dart';

/// Compact card shown when a ride line is selected on the map.
class ActivityInfoOverlay extends StatelessWidget {
  const ActivityInfoOverlay({
    super.key,
    required this.ride,
    required this.onClose,
  });

  final MapRideInfo ride;
  final VoidCallback onClose;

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
        child: DecoratedBox(
          decoration: MapChromeDecorations.parchmentPanel(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ride.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: MapChromeTheme.brownText,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta.join(' · '),
                          maxLines: 1,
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
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  tooltip: 'Close',
                  onPressed: onClose,
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: MapChromeTheme.brownText.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
