import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import '../map/ride_geojson_cache.dart';
import 'ride_list_tile.dart';
import 'rides_filter.dart';
import 'rides_filter_store.dart';

abstract class RideCatalogSource {
  Future<Map<String, dynamic>> listActivities({
    int limit = 30,
    String? cursor,
    Map<String, dynamic>? filters,
  });

  Future<Map<String, dynamic>> mapGeoJson({
    DateTime? after,
    Map<String, dynamic>? filters,
  });
}

class ApiRideCatalogSource implements RideCatalogSource {
  ApiRideCatalogSource([ActivityApiService? api])
    : _api = api ?? ActivityApiService();

  final ActivityApiService _api;

  @override
  Future<Map<String, dynamic>> listActivities({
    int limit = 30,
    String? cursor,
    Map<String, dynamic>? filters,
  }) {
    return _api.listActivities(limit: limit, cursor: cursor, filters: filters);
  }

  @override
  Future<Map<String, dynamic>> mapGeoJson({
    DateTime? after,
    Map<String, dynamic>? filters,
  }) {
    return _api.mapGeoJson(after: after, filters: filters);
  }
}

class RideListSnapshot {
  const RideListSnapshot({
    this.items = const [],
    this.nextCursor,
    this.total = 0,
    this.distanceM = 0,
    this.durationS = 0,
    this.totalsKnown = false,
  });

  final List<ActivityListItem> items;
  final String? nextCursor;
  final int total;
  final double distanceM;
  final int durationS;
  final bool totalsKnown;

  Map<String, dynamic> toJson() {
    return {
      'items': [for (final item in items) item.toJson()],
      'next_cursor': nextCursor,
      'total': total,
      if (totalsKnown) 'distance_m': distanceM,
      if (totalsKnown) 'duration_s': durationS,
    };
  }

  factory RideListSnapshot.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List? ?? const [];
    return RideListSnapshot(
      items: [
        for (final item in raw)
          if (item is Map)
            ActivityListItem.fromJson(Map<String, dynamic>.from(item)),
      ],
      nextCursor: json['next_cursor'] as String?,
      total: (json['total'] as num?)?.toInt() ?? 0,
      distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
      durationS: (json['duration_s'] as num?)?.toInt() ?? 0,
      totalsKnown: json.containsKey('distance_m'),
    );
  }
}

/// Stable filesystem-safe key for a ride filter. Empty filters use `all`.
@visibleForTesting
String rideFilterCacheKey(RidesFilter filter) {
  final params = filter.toQueryParameters();
  if (params.isEmpty) return 'all';
  final keys = params.keys.toList()..sort();
  final parts = <String>[];
  for (final key in keys) {
    final value = params[key];
    if (value is List) {
      final items = [for (final item in value) '$item']..sort();
      parts.add('$key=${items.join(',')}');
    } else {
      parts.add('$key=$value');
    }
  }
  return parts.join('&');
}

/// Disk+memory catalog of the signed-in rider's list page and map GeoJSON.
class RideCatalogStore extends ChangeNotifier {
  RideCatalogStore({
    AppCache? cache,
    RideCatalogSource? source,
    RidesFilterStore? filters,
    bool listen = true,
  }) : _cache = cache ?? AppCache.instance,
       _source = source ?? ApiRideCatalogSource(),
       _filters = filters ?? RidesFilterStore.instance,
       _listen = listen {
    if (_listen) {
      AuthService.loginListenable.addListener(_onAuthChanged);
      RideMapRefresh.tick.addListener(_onRidesChanged);
      _filters.addListener(_onFilterChanged);
    }
  }

  static RideCatalogStore? _instance;
  static RideCatalogStore get instance => _instance ??= RideCatalogStore();
  static set instance(RideCatalogStore value) => _instance = value;

  final AppCache _cache;
  final RideCatalogSource _source;
  final RidesFilterStore _filters;
  final bool _listen;

  final RideGeoJsonCache mapCache = RideGeoJsonCache();
  RideListSnapshot list = const RideListSnapshot();
  bool listFetched = false;
  bool mapFetched = false;
  String? listError;
  int appliedGeneration = -1;
  String? _userId;
  String _filterKey = 'all';
  Future<void>? _hydrate;
  Timer? _refreshDebounce;
  Timer? _filterDebounce;
  bool _pendingFull = false;
  bool _mapFetching = false;
  bool _queuedFull = false;
  bool _queuedMerge = false;
  int _listRequestId = 0;

  @visibleForTesting
  static RideCatalogStore forTest({
    required AppCache cache,
    required RideCatalogSource source,
    required RidesFilterStore filters,
  }) {
    return RideCatalogStore(
      cache: cache,
      source: source,
      filters: filters,
      listen: false,
    );
  }

  List<ActivityListItem> get listItems => list.items;
  String? get nextCursor => list.nextCursor;
  int get total => list.total;
  bool get hasListItems => list.items.isNotEmpty;

  Future<void> hydrate() => _hydrate ??= _hydrateBody();

  Future<void> _hydrateBody() async {
    if (!_filters.ready) await _filters.ensureLoaded();
    _userId = AuthService.userId;
    if (!AuthService.isLoggedIn || _userId == null) {
      _clearMemory();
      notifyListeners();
      return;
    }
    await _loadFilterFromDisk();
    await Future.wait([refreshList(), refreshMap()]);
  }

  Future<void> refreshList() async {
    if (!AuthService.isLoggedIn || AuthService.accessToken == null) {
      _clearMemory();
      notifyListeners();
      return;
    }
    if (!_filters.ready) await _filters.ensureLoaded();
    final id = ++_listRequestId;
    final generation = _filters.generation;
    final key = rideFilterCacheKey(_filters.filter);
    try {
      final page = await _source.listActivities(
        filters: _filters.filter.toQueryParameters(),
      );
      if (id != _listRequestId) return;
      list = RideListSnapshot.fromJson(page);
      listFetched = true;
      listError = null;
      appliedGeneration = generation;
      _filterKey = key;
      notifyListeners();
      await _persistList();
    } catch (e) {
      if (id != _listRequestId) return;
      listFetched = true;
      if (list.items.isEmpty) listError = e.toString();
      notifyListeners();
    }
  }

  Future<void> refreshMap({bool merge = false}) async {
    if (_mapFetching) {
      if (merge) {
        _queuedMerge = true;
      } else {
        _queuedFull = true;
      }
      return;
    }
    if (!AuthService.isLoggedIn || AuthService.accessToken == null) {
      mapCache.clear();
      mapFetched = false;
      notifyListeners();
      return;
    }
    if (!_filters.ready) await _filters.ensureLoaded();
    _mapFetching = true;
    try {
      final generation = _filters.generation;
      final key = rideFilterCacheKey(_filters.filter);
      final incremental =
          merge &&
          generation == appliedGeneration &&
          !mapCache.isEmpty &&
          mapCache.latestCreatedAt != null;
      final geo = await _source.mapGeoJson(
        after: incremental ? mapCache.latestCreatedAt : null,
        filters: _filters.filter.toQueryParameters(),
      );
      final features = geo['features'];
      if (!incremental) {
        mapCache.replace(features is List ? features : const []);
      } else if (features is List && features.isNotEmpty) {
        mapCache.merge(features);
      }
      mapFetched = true;
      appliedGeneration = generation;
      _filterKey = key;
      notifyListeners();
      if (!incremental || (features is List && features.isNotEmpty)) {
        await _persistMap();
      }
    } catch (_) {
      // Keep the last successful draw.
    } finally {
      _mapFetching = false;
      final replayFull = _queuedFull;
      final replayMerge = _queuedMerge;
      _queuedFull = false;
      _queuedMerge = false;
      if (replayFull || replayMerge) {
        unawaited(refreshMap(merge: !replayFull));
      }
    }
  }

  void scheduleRefresh({bool merge = false}) {
    if (!merge) _pendingFull = true;
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 1000), () {
      final full = _pendingFull;
      _pendingFull = false;
      unawaited(refreshMap(merge: !full));
      unawaited(refreshList());
    });
  }

  Future<void> clearUser() async {
    final id = _userId;
    _hydrate = null;
    _clearMemory();
    notifyListeners();
    if (id != null && id.isNotEmpty) {
      await _cache.deletePrefix('users/$id');
    }
    _userId = null;
  }

  @override
  void dispose() {
    _refreshDebounce?.cancel();
    _filterDebounce?.cancel();
    if (_listen) {
      AuthService.loginListenable.removeListener(_onAuthChanged);
      RideMapRefresh.tick.removeListener(_onRidesChanged);
      _filters.removeListener(_onFilterChanged);
    }
    super.dispose();
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn) {
      _hydrate = null;
      unawaited(hydrate());
      return;
    }
    unawaited(clearUser());
  }

  void _onRidesChanged() {
    if (!AuthService.isLoggedIn) return;
    scheduleRefresh(merge: RideMapRefresh.merge);
  }

  void _onFilterChanged() {
    if (_filters.generation == appliedGeneration &&
        rideFilterCacheKey(_filters.filter) == _filterKey) {
      return;
    }
    _filterDebounce?.cancel();
    _filterDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_applyFilter());
    });
  }

  Future<void> _applyFilter() async {
    _userId = AuthService.userId ?? _userId;
    await _loadFilterFromDisk();
    if (!AuthService.isLoggedIn) return;
    await Future.wait([refreshList(), refreshMap()]);
  }

  Future<void> _loadFilterFromDisk() async {
    final userId = AuthService.userId ?? _userId;
    final key = rideFilterCacheKey(_filters.filter);
    _filterKey = key;
    appliedGeneration = _filters.generation;
    if (userId == null || userId.isEmpty) {
      _clearMemory();
      notifyListeners();
      return;
    }
    _userId = userId;
    final listJson = await _cache.read(_listKey(userId, key));
    if (listJson != null) {
      list = RideListSnapshot.fromJson(listJson);
      listFetched = true;
      listError = null;
    } else {
      list = const RideListSnapshot();
      listFetched = false;
      listError = null;
    }
    final mapJson = await _cache.read(_mapKey(userId, key));
    if (mapJson != null) {
      final features = mapJson['features'];
      mapCache.replace(features is List ? features : const []);
      mapFetched = true;
    } else {
      mapCache.clear();
      mapFetched = false;
    }
    notifyListeners();
  }

  Future<void> _persistList() async {
    final userId = _userId;
    if (userId == null) return;
    await _cache.write(_listKey(userId, _filterKey), list.toJson());
  }

  Future<void> _persistMap() async {
    final userId = _userId;
    if (userId == null) return;
    await _cache.write(_mapKey(userId, _filterKey), {
      'type': 'FeatureCollection',
      'latest_created_at': mapCache.latestCreatedAt?.toIso8601String(),
      'features': mapCache.features.toList(growable: false),
    });
  }

  void _clearMemory() {
    list = const RideListSnapshot();
    listFetched = false;
    mapFetched = false;
    listError = null;
    appliedGeneration = -1;
    mapCache.clear();
  }

  static String _listKey(String userId, String filterKey) =>
      'users/$userId/rides/list_$filterKey';

  static String _mapKey(String userId, String filterKey) =>
      'users/$userId/rides/map_$filterKey';
}
