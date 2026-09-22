import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/route_builder_api_service.dart';

abstract class TrackDetailSource {
  Future<TrackDetail> fetchDetail({required String id, required bool isRoute});
}

class ApiTrackDetailSource implements TrackDetailSource {
  ApiTrackDetailSource([RouteBuilderApiService? api])
    : _api = api ?? RouteBuilderApiService();

  final RouteBuilderApiService _api;

  @override
  Future<TrackDetail> fetchDetail({required String id, required bool isRoute}) {
    return _api.fetchDetail(id: id, isRoute: isRoute);
  }
}

/// Disk+memory cache of ride and route track payloads.
class TrackDetailStore extends ChangeNotifier {
  TrackDetailStore({
    AppCache? cache,
    TrackDetailSource? source,
    bool listen = true,
  }) : _cache = cache ?? AppCache.instance,
       _source = source ?? ApiTrackDetailSource(),
       _listen = listen {
    if (_listen) {
      AuthService.loginListenable.addListener(_onAuthChanged);
    }
  }

  static TrackDetailStore? _instance;
  static TrackDetailStore get instance => _instance ??= TrackDetailStore();
  static set instance(TrackDetailStore value) => _instance = value;

  final AppCache _cache;
  final TrackDetailSource _source;
  final bool _listen;
  final Map<String, TrackDetail> _details = {};
  String? _userId;

  @visibleForTesting
  static TrackDetailStore forTest({
    required AppCache cache,
    required TrackDetailSource source,
  }) {
    return TrackDetailStore(cache: cache, source: source, listen: false);
  }

  TrackDetail? get(String id, {required bool isRoute}) =>
      _details[_memoryKey(id, isRoute)];

  Future<TrackDetail?> hydrate(String id, {required bool isRoute}) async {
    _userId = AuthService.userId ?? _userId;
    final memoryKey = _memoryKey(id, isRoute);
    final existing = _details[memoryKey];
    if (existing != null) return existing;
    final diskKey = _diskKey(_userId, id, isRoute);
    if (diskKey == null) return null;
    final json = await _cache.read(diskKey);
    if (json == null) return null;
    final cached = TrackDetail.fromJson(json, isRoute: isRoute);
    _details[memoryKey] = cached;
    notifyListeners();
    return cached;
  }

  Future<TrackDetail> refresh(String id, {required bool isRoute}) async {
    _userId = AuthService.userId ?? _userId;
    final memoryKey = _memoryKey(id, isRoute);
    final fresh = await _source.fetchDetail(id: id, isRoute: isRoute);
    _details[memoryKey] = fresh;
    notifyListeners();
    final diskKey = _diskKey(_userId, id, isRoute);
    if (diskKey != null) {
      await _cache.write(diskKey, fresh.toJson());
    }
    return fresh;
  }

  Future<TrackDetail> load({required String id, required bool isRoute}) async {
    final cached = await hydrate(id, isRoute: isRoute);
    try {
      return await refresh(id, isRoute: isRoute);
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<void> clearUser() async {
    final id = _userId;
    _details.clear();
    notifyListeners();
    if (id != null && id.isNotEmpty) {
      await _cache.deletePrefix('users/$id/tracks');
    }
    _userId = null;
  }

  @override
  void dispose() {
    if (_listen) {
      AuthService.loginListenable.removeListener(_onAuthChanged);
    }
    super.dispose();
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn) {
      _userId = AuthService.userId;
      return;
    }
    unawaited(clearUser());
  }

  static String _memoryKey(String id, bool isRoute) =>
      '${isRoute ? 'route' : 'ride'}_$id';

  static String? _diskKey(String? userId, String id, bool isRoute) {
    if (userId == null || userId.isEmpty) return null;
    final kind = isRoute ? 'route' : 'ride';
    return 'users/$userId/tracks/${kind}_$id';
  }
}
