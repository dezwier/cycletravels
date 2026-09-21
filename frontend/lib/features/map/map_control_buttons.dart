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
  });

  final VoidCallback onCenterLocation;
  final VoidCallback? onFilter;
  final bool filterActive;
  final bool locationBusy;
  final double? bottom;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 12,
      bottom: bottom ?? MapChromeInsets.fabBottom(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChromeFab(
            heroTag: 'map_location',
            tooltip: 'Center on my location',
            tone: ChromeFabTone.warm,
            onPressed: locationBusy ? null : onCenterLocation,
            child: const Icon(Icons.my_location),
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
    );
  }
}
