import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted map chrome preferences. Place labels default on.
class MapSettingsStore extends ChangeNotifier {
  MapSettingsStore();

  static final MapSettingsStore instance = MapSettingsStore();
  static const storageKey = 'map_show_place_labels';

  bool showPlaceLabels = true;
  Future<void>? _loading;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      showPlaceLabels = prefs.getBool(storageKey) ?? true;
    } catch (_) {
      showPlaceLabels = true;
    }
    notifyListeners();
  }

  void setShowPlaceLabels(bool value) {
    if (showPlaceLabels == value) return;
    showPlaceLabels = value;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(storageKey, showPlaceLabels);
    } catch (_) {}
  }
}
