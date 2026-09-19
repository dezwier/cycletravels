import 'package:flutter/material.dart';

import '../../shell/map_chrome_insets.dart';
import '../../widgets/chrome_fab.dart';
import '../../widgets/zoom_slider.dart';

/// Right-side zoom slider, location center FAB, and optional leading actions.
class MapControlButtons extends StatelessWidget {
  const MapControlButtons({
    super.key,
    required this.currentZoom,
    required this.onZoomChanged,
    required this.onCenterLocation,
    this.locationBusy = false,
    this.leadingActions = const [],
  });

  final double currentZoom;
  final ValueChanged<double> onZoomChanged;
  final VoidCallback onCenterLocation;
  final bool locationBusy;
  final List<Widget> leadingActions;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 12,
      bottom: MapChromeInsets.fabBottom(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...leadingActions,
          if (leadingActions.isNotEmpty) const SizedBox(height: 8),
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

class PoiDownloadFab extends StatelessWidget {
  const PoiDownloadFab({
    super.key,
    required this.onPressed,
    required this.busy,
    required this.cached,
  });

  final VoidCallback? onPressed;
  final bool busy;
  final bool cached;

  @override
  Widget build(BuildContext context) {
    return ChromeFab(
      heroTag: 'map_poi_download',
      tooltip: cached ? 'Using cached POIs' : 'Download POIs for current view',
      onPressed: onPressed,
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(cached ? Icons.cloud_done : Icons.cloud_download),
    );
  }
}
