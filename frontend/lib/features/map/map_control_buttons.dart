import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../widgets/chrome_fab.dart';

/// Right-side location center FAB and optional ride filter.
class MapControlButtons extends StatelessWidget {
  const MapControlButtons({
    super.key,
    required this.onCenterLocation,
    this.onFilter,
    this.filterActive = false,
    this.locationBusy = false,
    this.bottom,
    this.actions = const [],
    this.centerIcon = Icons.my_location,
    this.centerTooltip = 'Center on my location',
    this.opacity = 1,
  });

  final VoidCallback onCenterLocation;
  final VoidCallback? onFilter;
  final bool filterActive;
  final bool locationBusy;
  final double? bottom;
  final List<Widget> actions;
  final IconData centerIcon;
  final String centerTooltip;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 12,
      bottom: bottom ?? MapChromeInsets.fabBottom(context),
      child: IgnorePointer(
        key: const ValueKey('map-control-buttons-fade'),
        ignoring: opacity <= 0,
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChromeFab(
                heroTag: 'map_location',
                tooltip: centerTooltip,
                tone: ChromeFabTone.warm,
                onPressed: locationBusy ? null : onCenterLocation,
                child: Icon(centerIcon),
              ),
              if (onFilter != null) ...[
                const SizedBox(height: 8),
                ChromeFab(
                  heroTag: 'map_filter',
                  tooltip: 'Filter rides',
                  tone: ChromeFabTone.warm,
                  active: filterActive,
                  onPressed: onFilter,
                  child: const Icon(Icons.filter_alt_rounded),
                ),
              ],
              for (final action in actions) ...[
                const SizedBox(height: 8),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
