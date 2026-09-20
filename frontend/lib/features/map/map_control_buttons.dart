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
  });

  final VoidCallback onCenterLocation;
  final VoidCallback? onFilter;
  final bool filterActive;
  final bool locationBusy;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 12,
      bottom: MapChromeInsets.fabBottom(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChromeFab(
            heroTag: 'map_location',
            tooltip: 'Center on my location',
            tone: ChromeFabTone.warm,
            onPressed: locationBusy ? null : onCenterLocation,
            child: locationBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.my_location),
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
        ],
      ),
    );
  }
}
