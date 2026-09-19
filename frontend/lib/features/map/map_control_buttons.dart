import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../widgets/chrome_fab.dart';
import '../../widgets/zoom_slider.dart';

/// Right-side zoom slider and location center FAB.
class MapControlButtons extends StatelessWidget {
  const MapControlButtons({
    super.key,
    required this.currentZoom,
    required this.onZoomChanged,
    required this.onCenterLocation,
    this.onFilter,
    this.filterActive = false,
    this.locationBusy = false,
  });

  final double currentZoom;
  final ValueChanged<double> onZoomChanged;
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
          ZoomSlider(currentZoom: currentZoom, onZoomChanged: onZoomChanged),
          const SizedBox(height: 8),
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
