import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/cache/app_cache.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/story_api_service.dart';
import '../rides/ride_catalog_store.dart';
import '../rides/ride_list_tile.dart';

class StoryKind {
  static const travel = 'travel';
  static const planned = 'planned';
}

abstract class StoryCatalogSource {
  Future<List<Map<String, dynamic>>> getAllStories();
  Future<Map<String, dynamic>> getStory(String storyId);
  Future<Map<String, dynamic>> storyStats(String storyId);
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  });
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId);
}

class ApiStoryCatalogSource implements StoryCatalogSource {
  ApiStoryCatalogSource({this.kind = StoryKind.travel, StoryApiService? api})
    : _api = api ?? StoryApiService();

  final String kind;
  final StoryApiService _api;

  @override
  Future<List<Map<String, dynamic>>> getAllStories() =>
      _api.getAllStories(kind: kind);

  @override
  Future<Map<String, dynamic>> getStory(String storyId) =>
      _api.getStory(storyId);

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) =>
      _api.storyStats(storyId);

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) {
    return _api.listStoryActivities(
      storyId: storyId,
      limit: limit,
      cursor: cursor,
    );
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) =>
      _api.storyMapGeoJson(storyId);
}

class StoryRidesSnapshot {
  const StoryRidesSnapshot({
    this.items = const [],
    this.nextCursor,
    this.total = 0,
  });

  final List<ActivityListItem> items;
  final String? nextCursor;
  final int total;

  Map<String, dynamic> toJson() => RideListSnapshot(
    items: items,
    nextCursor: nextCursor,
    total: total,
  ).toJson();

  factory StoryRidesSnapshot.fromJson(Map<String, dynamic> json) {
    final page = RideListSnapshot.fromJson(json);
    return StoryRidesSnapshot(
      items: page.items,
      nextCursor: page.nextCursor,
      total: page.total,
    );
  }
}

/// Disk+memory catalog of story list, detail, stats, rides, and map GeoJSON.
class StoryCatalogStore extends ChangeNotifier {
  StoryCatalogStore({
    this.kind = StoryKind.travel,
    AppCache? cache,
    StoryCatalogSource? source,
    bool listen = true,
  }) : _cache = cache ?? AppCache.instance,
       _source = source ?? ApiStoryCatalogSource(kind: kind),
       _listen = listen {
    if (_listen) {
      StoryCatalogRefresh.tick.addListener(_onStoriesChanged);
    }
  }

  static StoryCatalogStore? _instance;
  static StoryCatalogStore? _planned;
  static StoryCatalogStore get instance => _instance ??= StoryCatalogStore();
  static set instance(StoryCatalogStore value) => _instance = value;
  static StoryCatalogStore get planned =>
      _planned ??= StoryCatalogStore(kind: StoryKind.planned);

  static StoryCatalogStore forKind(String kind) =>
      kind == StoryKind.planned ? planned : instance;

  final String kind;
  final AppCache _cache;
  final StoryCatalogSource _source;
  final bool _listen;

  List<Map<String, dynamic>> stories = [];
  bool listFetched = false;
  String? listError;
  final Map<String, Map<String, dynamic>> _details = {};
  final Map<String, Map<String, dynamic>> _stats = {};
  final Map<String, StoryRidesSnapshot> _rides = {};
  final Map<String, Map<String, dynamic>> _maps = {};
  final Map<String, bool> _storyFetched = {};
  final Map<String, Future<void>> _storyLoads = {};
  Future<void>? _hydrate;
  int _listRequestId = 0;

  @visibleForTesting
  static StoryCatalogStore forTest({
    required AppCache cache,
    required StoryCatalogSource source,
  }) {
    return StoryCatalogStore(cache: cache, source: source, listen: false);
  }

  bool get hasStories => stories.isNotEmpty;

  Map<String, dynamic>? story(String id) => _details[id];
  Map<String, dynamic>? stats(String id) => _stats[id];
  StoryRidesSnapshot rides(String id) =>
      _rides[id] ?? const StoryRidesSnapshot();
  Map<String, dynamic>? mapGeoJson(String id) => _maps[id];
  bool storyFetched(String id) => _storyFetched[id] == true;

  Future<void> hydrate() => _hydrate ??= _hydrateBody();

  Future<void> _hydrateBody() async {
    final cached = await _cache.read(_listKey);
    if (cached != null) {
      stories = _asStoryList(cached['items']);
      listFetched = true;
      _indexList(stories);
      notifyListeners();
    }
    await refreshList();
  }

  Future<void> refreshList() async {
    final id = ++_listRequestId;
    try {
      final items = await _source.getAllStories();
      if (id != _listRequestId) return;
      stories = [for (final item in items) Map<String, dynamic>.from(item)];
      listFetched = true;
      listError = null;
      _indexList(stories);
      notifyListeners();
      await _cache.write(_listKey, {'items': stories});
    } catch (e) {
      if (id != _listRequestId) return;
      listFetched = true;
      if (stories.isEmpty) listError = e.toString();
      notifyListeners();
    }
  }

  Future<void> ensureStory(String id) async {
    final existing = _storyLoads[id];
    if (existing != null) return existing;
    final pending = _loadStory(id);
    _storyLoads[id] = pending;
    try {
      await pending;
    } finally {
      _storyLoads.remove(id);
    }
  }

  Future<Map<String, dynamic>> _allStoryActivities(String id) async {
    final items = <Object?>[];
    final seen = <String>{};
    String? cursor;
    var total = 0;
    var distanceM = 0.0;
    var durationS = 0;
    while (true) {
      final page = await _source.listStoryActivities(
        storyId: id,
        limit: 100,
        cursor: cursor,
      );
      final pageItems = page['items'] as List? ?? const [];
      var added = 0;
      for (final raw in pageItems) {
        if (raw is! Map) continue;
        final itemId = '${raw['id'] ?? ''}';
        if (itemId.isNotEmpty && !seen.add(itemId)) continue;
        items.add(raw);
        added++;
      }
      total = (page['total'] as num?)?.toInt() ?? items.length;
      distanceM = (page['distance_m'] as num?)?.toDouble() ?? distanceM;
      durationS = (page['duration_s'] as num?)?.toInt() ?? durationS;
      final next = page['next_cursor'] as String?;
      if (added == 0 ||
          next == null ||
          next.isEmpty ||
          next == cursor ||
          items.length >= total) {
        return {
          'items': items,
          'next_cursor': null,
          'total': total,
          'distance_m': distanceM,
          'duration_s': durationS,
        };
      }
      cursor = next;
    }
  }

  Future<void> _loadStory(String id) async {
    await _hydrateStoryFromDisk(id);
    try {
      final detail = await _source.getStory(id);
      final stats = await _source.storyStats(id);
      final rides = await _allStoryActivities(id);
      final map = await _source.storyMapGeoJson(id);
      _details[id] = Map<String, dynamic>.from(
        _mergeStory(_details[id], detail),
      );
      _stats[id] = Map<String, dynamic>.from(stats);
      _rides[id] = StoryRidesSnapshot.fromJson(rides);
      _maps[id] = Map<String, dynamic>.from(map);
      _storyFetched[id] = true;
      _patchListItem(_details[id]!);
      notifyListeners();
      await _persistStory(id);
    } catch (_) {
      _storyFetched[id] = true;
      notifyListeners();
    }
  }

  Future<void> _persistStory(String id) async {
    final detail = _details[id];
    if (detail != null) await _cache.write(_detailKey(id), detail);
    final stats = _stats[id];
    if (stats != null) await _cache.write(_statsKey(id), stats);
    final rides = _rides[id];
    if (rides != null) await _cache.write(_ridesKey(id), rides.toJson());
    final map = _maps[id];
    if (map != null) await _cache.write(_mapKey(id), map);
    await _cache.write(_listKey, {'items': stories});
  }

  void setList(List<Map<String, dynamic>> next) {
    stories = [for (final item in next) Map<String, dynamic>.from(item)];
    _indexList(stories);
    notifyListeners();
    unawaited(_cache.write(_listKey, {'items': stories}));
  }

  void upsertStory(Map<String, dynamic> story) {
    final id = '${story['id'] ?? ''}';
    if (id.isEmpty) return;
    _details[id] = _mergeStory(_details[id], story);
    _patchListItem(_details[id]!);
    notifyListeners();
    unawaited(_cache.write(_detailKey(id), _details[id]!));
    unawaited(_cache.write(_listKey, {'items': stories}));
  }

  Future<void> removeStory(String id) async {
    stories = [
      for (final story in stories)
        if ('${story['id']}' != id) story,
    ];
    _details.remove(id);
    _stats.remove(id);
    _rides.remove(id);
    _maps.remove(id);
    _storyFetched.remove(id);
    notifyListeners();
    await _cache.write(_listKey, {'items': stories});
    await _cache.delete(_detailKey(id));
    await _cache.delete(_statsKey(id));
    await _cache.delete(_ridesKey(id));
    await _cache.delete(_mapKey(id));
  }

  Future<void> invalidateStory(String id, {bool dropMap = true}) async {
    if (dropMap) {
      _maps.remove(id);
      _rides.remove(id);
      _stats.remove(id);
      await Future.wait([
        _cache.delete(_mapKey(id)),
        _cache.delete(_ridesKey(id)),
        _cache.delete(_statsKey(id)),
      ]);
    }
    _storyFetched[id] = false;
    notifyListeners();
    await ensureStory(id);
  }

  @override
  void dispose() {
    if (_listen) {
      StoryCatalogRefresh.tick.removeListener(_onStoriesChanged);
    }
    super.dispose();
  }

  void _onStoriesChanged() {
    final id = StoryCatalogRefresh.storyId;
    final dropMap = StoryCatalogRefresh.dropMap;
    unawaited(refreshList());
    if (id != null && id.isNotEmpty) {
      unawaited(invalidateStory(id, dropMap: dropMap));
    }
  }

  Future<void> _hydrateStoryFromDisk(String id) async {
    var changed = false;
    final detail = await _cache.read(_detailKey(id));
    if (detail != null) {
      _details[id] = _mergeStory(_details[id], detail);
      changed = true;
    }
    final stats = await _cache.read(_statsKey(id));
    if (stats != null) {
      _stats[id] = stats;
      changed = true;
    }
    final rides = await _cache.read(_ridesKey(id));
    if (rides != null) {
      _rides[id] = StoryRidesSnapshot.fromJson(rides);
      changed = true;
    }
    final map = await _cache.read(_mapKey(id));
    if (map != null) {
      _maps[id] = map;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  void _indexList(List<Map<String, dynamic>> items) {
    for (final item in items) {
      final id = '${item['id'] ?? ''}';
      if (id.isEmpty) continue;
      _details[id] = _mergeStory(_details[id], item);
    }
  }

  void _patchListItem(Map<String, dynamic> story) {
    final id = '${story['id'] ?? ''}';
    if (id.isEmpty) return;
    final index = stories.indexWhere((item) => '${item['id']}' == id);
    if (index >= 0) {
      stories[index] = _mergeStory(stories[index], story);
    } else {
      stories = [Map<String, dynamic>.from(story), ...stories];
    }
  }

  static List<Map<String, dynamic>> _asStoryList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static bool _hasRoutePreview(Object? raw) {
    if (raw is! List) return false;
    for (final line in raw) {
      if (line is! List) continue;
      var points = 0;
      for (final item in line) {
        if (item is List && item.length >= 2) points++;
      }
      if (points >= 2) return true;
    }
    return false;
  }

  static Map<String, dynamic> _mergeStory(
    Map<String, dynamic>? current,
    Map<String, dynamic> incoming,
  ) {
    if (current == null) return Map<String, dynamic>.from(incoming);
    const keepIfIncomingNull = [
      'distance_m',
      'first_activity_at',
      'last_activity_at',
    ];
    final merged = {
      ...current,
      ...incoming,
      for (final key in keepIfIncomingNull)
        if (incoming[key] == null && current[key] != null) key: current[key],
    };
    if (!_hasRoutePreview(merged['preview']) &&
        _hasRoutePreview(current['preview'])) {
      merged['preview'] = current['preview'];
    }
    return merged;
  }

  String get _listKey =>
      kind == StoryKind.planned ? 'stories/planned/list' : 'stories/list';
  static String _detailKey(String id) => 'stories/$id/detail';
  static String _statsKey(String id) => 'stories/$id/stats';
  static String _ridesKey(String id) => 'stories/$id/rides';
  static String _mapKey(String id) => 'stories/$id/map';
}
