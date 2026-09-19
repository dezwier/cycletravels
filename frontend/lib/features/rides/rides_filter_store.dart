import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import 'rides_filter.dart';

/// Shared ride filters for the map overlay and the rides list.
class RidesFilterStore extends ChangeNotifier {
  RidesFilterStore({ActivityApiService? api})
    : _api = api ?? ActivityApiService();

  static final RidesFilterStore instance = RidesFilterStore();

  final ActivityApiService _api;
  Future<void>? _loading;

  RidesFilter filter = const RidesFilter();
  ActivityFacets facets = const ActivityFacets();
  int generation = 0;
  bool ready = false;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      filter = await RidesFilter.load();
    } catch (_) {
      filter = const RidesFilter();
    }
    ready = true;
    notifyListeners();
    await refreshFacets();
  }

  Future<void> refreshFacets() async {
    if (!AuthService.isLoggedIn) {
      facets = const ActivityFacets();
      notifyListeners();
      return;
    }
    try {
      facets = ActivityFacets.fromJson(await _api.activityFacets());
      notifyListeners();
    } catch (_) {}
  }

  void setFilter(RidesFilter next) {
    if (next == filter) return;
    filter = next;
    generation++;
    notifyListeners();
    unawaited(next.persist());
  }
}
