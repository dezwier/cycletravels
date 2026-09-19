import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/// Mapbox Standard basemap look (monochrome, unlabeled, day/dusk).
class MapboxBasemapConfig {
  MapboxBasemapConfig._();

  static const String importId = 'basemap';

  static String lightPresetForBrightness(Brightness brightness) {
    return brightness == Brightness.dark ? 'dusk' : 'day';
  }

  static Map<String, Object> styleConfig({
    Brightness brightness = Brightness.light,
    bool show3dObjects = false,
  }) {
    return {
      'theme': 'monochrome',
      'lightPreset': lightPresetForBrightness(brightness),
      'show3dObjects': show3dObjects,
      'showPlaceLabels': false,
      'showRoadLabels': false,
      'showPointOfInterestLabels': false,
      'showTransitLabels': false,
      'showLandmarkIcons': false,
      'showLandmarkIconLabels': false,
      'showIndoorLabels': false,
    };
  }

  static Future<void> apply(
    MapboxMap map, {
    required Brightness brightness,
  }) async {
    try {
      await map.style.setStyleImportConfigProperties(
        importId,
        styleConfig(brightness: brightness),
      );
    } catch (_) {
      // Standard import config is optional.
    }
    // Standard defaults to globe, which tapers overlay lines toward the
    // far/north edge of the view. Mercator keeps stroke width even.
    await map.style.setProjection(
      StyleProjection(name: StyleProjectionName.mercator),
    );
  }
}
