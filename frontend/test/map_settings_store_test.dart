import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/core/config/mapbox_basemap_config.dart';
import 'package:cycle_travels/features/map/map_settings_store.dart';

void main() {
  test('place labels are on by default in the basemap config', () {
    expect(
      MapboxBasemapConfig.styleConfig()['showPlaceLabels'],
      isTrue,
    );
    expect(
      MapboxBasemapConfig.styleConfig(showPlaceLabels: false)['showRoadLabels'],
      isFalse,
    );
    expect(
      MapboxBasemapConfig.styleConfig(showMapLabels: true)['showPlaceLabels'],
      isTrue,
    );
    expect(
      MapboxBasemapConfig.styleConfig(showMapLabels: true)['showRoadLabels'],
      isTrue,
    );
    expect(
      MapboxBasemapConfig.styleConfig(
        showMapLabels: true,
      )['showPointOfInterestLabels'],
      isTrue,
    );
  });

  test('map settings default to showing place labels', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MapSettingsStore();
    expect(store.showPlaceLabels, isTrue);
    await store.ensureLoaded();
    expect(store.showPlaceLabels, isTrue);
  });

  test('map settings restore a stored off preference', () async {
    SharedPreferences.setMockInitialValues({
      MapSettingsStore.storageKey: false,
    });
    final store = MapSettingsStore();
    await store.ensureLoaded();
    expect(store.showPlaceLabels, isFalse);
  });
}
