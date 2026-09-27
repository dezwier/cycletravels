import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/// Mapbox Standard basemap look (monochrome, day/dusk).
class MapboxBasemapConfig {
  MapboxBasemapConfig._();

  static const String importId = 'basemap';

  static String lightPresetForBrightness(Brightness brightness) {
    return brightness == Brightness.dark ? 'dusk' : 'day';
  }

  static Map<String, Object> styleConfig({
    Brightness brightness = Brightness.light,
    bool show3dObjects = false,
    bool showPlaceLabels = true,
    bool showMapLabels = false,
  }) {
    final labels = showMapLabels;
    return {
      'theme': 'monochrome',
      'lightPreset': lightPresetForBrightness(brightness),
      'show3dObjects': show3dObjects,
      'showPlaceLabels': labels || showPlaceLabels,
      'showRoadLabels': labels,
      'showPointOfInterestLabels': labels,
      'showTransitLabels': labels,
      'showLandmarkIcons': false,
      'showLandmarkIconLabels': labels,
      'showIndoorLabels': false,
    };
  }

  static Future<void> apply(
    MapboxMap map, {
    required Brightness brightness,
    bool showPlaceLabels = true,
    bool showMapLabels = false,
  }) async {
    try {
      await map.style.setStyleImportConfigProperties(
        importId,
        styleConfig(
          brightness: brightness,
          showPlaceLabels: showPlaceLabels,
          showMapLabels: showMapLabels,
        ),
      );
    } catch (_) {
      // Standard import config is optional.
    }
    // Standard is globe; set it explicitly in case a prior session left Mercator.
    await map.style.setProjection(
      StyleProjection(name: StyleProjectionName.globe),
    );
  }
}
