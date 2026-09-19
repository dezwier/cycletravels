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
    this.locationBusy = false,
  });

  final double currentZoom;
  final ValueChanged<double> onZoomChanged;
  final VoidCallback onCenterLocation;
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
        ],
      ),
    );
  }
}
