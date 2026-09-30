import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';

abstract class MoreStatsSource {
  Future<Map<String, dynamic>> fetch();
}

class ApiMoreStatsSource implements MoreStatsSource {
  ApiMoreStatsSource([ActivityApiService? api])
    : _api = api ?? ActivityApiService();

  final ActivityApiService _api;

  @override
  Future<Map<String, dynamic>> fetch() {
    return _api.getStats(highlights: true, charts: true, exploration: true);
  }
}

/// Memory and disk cache of the Ride stats sheet.
///
/// Opening More reads this cache. A new network load runs only after rides
/// change or when nothing is cached yet.
class MoreStatsStore extends ChangeNotifier {
  MoreStatsStore({
    AppCache? cache,
    MoreStatsSource? source,
    bool listen = true,
    Duration debounce = const Duration(milliseconds: 400),
    String? userId,
  }) : _cache = cache ?? AppCache.instance,
       _source = source ?? ApiMoreStatsSource(),
       _debounceDuration = debounce,
       _userId = userId,
       _listen = listen {
    if (_listen) {
      RideMapRefresh.tick.addListener(_onRidesChanged);
      AuthService.loginListenable.addListener(_onAuthChanged);
    }
  }

  static MoreStatsStore? _instance;
  static MoreStatsStore get instance => _instance ??= MoreStatsStore();
  static set instance(MoreStatsStore value) => _instance = value;

  final AppCache _cache;
  final MoreStatsSource _source;
  final Duration _debounceDuration;
  final bool _listen;
  String? _userId;
  Map<String, dynamic>? _raw;
  var _hydrated = false;
  var _stale = false;
  var _failed = false;
  var _generation = 0;
  Timer? _debounce;
  Future<void>? _inFlight;

  Map<String, dynamic>? get raw => _raw;
  bool get failed => _failed;

  @visibleForTesting
  static MoreStatsStore forTest({
    required AppCache cache,
    required MoreStatsSource source,
    String userId = 'user',
  }) {
    return MoreStatsStore(
      cache: cache,
      source: source,
      listen: false,
      userId: userId,
    );
  }

  /// Shows the cached sheet when one exists. Fetches only if it is missing
  /// or rides have changed since it was stored.
  Future<void> ensure() async {
    if (_raw != null && !_stale) return;
    await _hydrate();
    if (_raw != null && !_stale) return;
    _debounce?.cancel();
    if (_stale) {
      _generation++;
      _inFlight = null;
    }
    await refresh();
  }

  /// Drops the fresh mark and loads again. Ride changes call this.
  @visibleForTesting
  Future<void> ridesChanged() {
    _stale = true;
    _debounce?.cancel();
    _generation++;
    _inFlight = null;
    return refresh();
  }

  Future<void> refresh() {
    final pending = _inFlight;
    if (pending != null) return pending;
    late final Future<void> tracked;
    tracked = _load().whenComplete(() {
      if (identical(_inFlight, tracked)) _inFlight = null;
    });
    _inFlight = tracked;
    return tracked;
  }

  Future<void> _load() async {
    final userId = _userId ?? AuthService.userId;
    _userId = userId;
    if (userId == null || userId.isEmpty) return;
    final generation = ++_generation;
    try {
      final raw = await _source.fetch();
      if (generation != _generation) return;
      _raw = raw;
      _stale = false;
      _failed = false;
      _hydrated = true;
      notifyListeners();
      await _cache.write(_diskKey(userId), raw);
    } catch (_) {
      if (generation != _generation) return;
      _failed = _raw == null;
      notifyListeners();
    }
  }

  Future<void> _hydrate() async {
    if (_hydrated) return;
    _hydrated = true;
    final userId = _userId ?? AuthService.userId;
    _userId = userId;
    if (userId == null || userId.isEmpty) return;
    final cached = await _cache.read(_diskKey(userId));
    if (cached == null || _raw != null) return;
    _raw = cached;
    _failed = false;
    notifyListeners();
  }

  void _onRidesChanged() {
    _stale = true;
    _generation++;
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      _inFlight = null;
      unawaited(refresh());
    });
  }

  void _onAuthChanged() {
    final id = AuthService.userId;
    if (id == _userId) return;
    _debounce?.cancel();
    _userId = id;
    _raw = null;
    _hydrated = false;
    _stale = false;
    _failed = false;
    _generation++;
    notifyListeners();
  }

  String _diskKey(String userId) => 'profile/$userId/more-stats';

  @override
  void dispose() {
    _debounce?.cancel();
    if (_listen) {
      RideMapRefresh.tick.removeListener(_onRidesChanged);
      AuthService.loginListenable.removeListener(_onAuthChanged);
    }
    super.dispose();
  }
}
