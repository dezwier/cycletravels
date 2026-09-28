import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/stories/story_catalog_store.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:cycle_travels/shared/cache/json_disk_cache.dart';

class _FakeStorySource implements StoryCatalogSource {
  _FakeStorySource({
    this.stories = const [],
    this.details = const {},
    this.stats = const {},
    this.rides = const {},
    this.maps = const {},
  });

  List<Map<String, dynamic>> stories;
  Map<String, Map<String, dynamic>> details;
  Map<String, Map<String, dynamic>> stats;
  Map<String, Map<String, dynamic>> rides;
  Map<String, Map<String, dynamic>> maps;
  int listCalls = 0;
  final List<String> ensured = [];
  List<Map<String, dynamic>>? activityPages;
  Future<void>? mapDelay;

  @override
  Future<List<Map<String, dynamic>>> getAllStories() async {
    listCalls += 1;
    return stories;
  }

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async {
    ensured.add(storyId);
    return details[storyId] ?? {'id': storyId};
  }

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async {
    return stats[storyId] ?? {'trips': 0};
  }

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    final pages = activityPages;
    if (pages == null) {
      return rides[storyId] ?? {'items': [], 'total': 0};
    }
    final index = cursor == null ? 0 : int.tryParse(cursor) ?? 0;
    return pages[index];
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async {
    final delay = mapDelay;
    if (delay != null) await delay;
    return maps[storyId] ?? {'type': 'FeatureCollection', 'features': []};
  }
}

void main() {
  late Directory root;
  late AppCache cache;
  late _FakeStorySource source;
  late StoryCatalogStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('story_catalog_');
    cache = AppCache(json: JsonDiskCache(root: root));
    source = _FakeStorySource(
      stories: [
        {'id': 's1', 'title': 'Alps'},
      ],
      details: {
        's1': {'id': 's1', 'title': 'Alps', 'text': 'Hello'},
      },
      stats: {
        's1': {'trips': 3, 'km': 12.0},
      },
      rides: {
        's1': {
          'items': [
            {'id': 'r1', 'name': 'Day 1'},
          ],
          'total': 1,
        },
      },
      maps: {
        's1': {
          'type': 'FeatureCollection',
          'features': [
            {
              'id': 'r1',
              'properties': {'id': 'r1'},
            },
          ],
        },
      },
    );
    store = StoryCatalogStore.forTest(cache: cache, source: source);
  });

  tearDown(() async {
    store.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('hydrate shows disk list then network', () async {
    await cache.write('stories/list', {
      'items': [
        {'id': 'cached', 'title': 'Old'},
      ],
    });
    final titles = <String>[];
    store.addListener(() {
      if (store.stories.isNotEmpty) {
        titles.add(store.stories.first['title'] as String);
      }
    });
    await store.hydrate();
    expect(titles.first, 'Old');
    expect(store.stories.single['id'], 's1');
    expect(source.listCalls, 1);
  });

  test(
    'ensureStory publishes the disk map before the network map returns',
    () async {
      await cache.write('stories/s1/map', {
        'type': 'FeatureCollection',
        'features': [
          {
            'id': 'cached',
            'properties': {'id': 'cached'},
          },
        ],
      });
      final gate = Completer<void>();
      source.mapDelay = gate.future;
      final seen = <String>[];
      store.addListener(() {
        final features = store.mapGeoJson('s1')?['features'];
        if (features is! List || features.isEmpty) return;
        final first = features.first;
        if (first is Map && first['id'] != null) seen.add('${first['id']}');
      });
      final pending = store.ensureStory('s1');
      for (var i = 0; i < 50 && seen.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(seen, ['cached']);
      gate.complete();
      await pending;
      expect(seen, ['cached', 'r1']);
    },
  );

  test('ensureStory loads every activity page', () async {
    source.activityPages = [
      {
        'items': [
          {'id': 'r1', 'name': 'Day 1', 'distance_m': 1000},
        ],
        'next_cursor': '1',
        'total': 2,
        'distance_m': 4692000,
      },
      {
        'items': [
          {'id': 'r2', 'name': 'Day 2', 'distance_m': 2000},
        ],
        'total': 2,
        'distance_m': 4692000,
      },
    ];
    await store.ensureStory('s1');
    expect(store.rides('s1').items.map((item) => item.ride.id), ['r1', 'r2']);
    expect(store.rides('s1').nextCursor, isNull);
    expect(store.rides('s1').total, 2);
  });

  test('opening a travel keeps the list route preview', () async {
    const preview = [
      [
        [4.0, 51.0],
        [4.2, 51.1],
      ],
    ];
    store.setList([
      {'id': 's1', 'title': 'Alps', 'preview': preview},
    ]);
    source.details['s1'] = {
      'id': 's1',
      'title': 'Alps',
      'text': 'Hello',
      'preview': [],
    };
    await store.ensureStory('s1');
    expect(store.stories.single['preview'], preview);
    expect(store.story('s1')?['preview'], preview);
  });

  test('ensureStory hydrates detail stats rides and map', () async {
    await store.ensureStory('s1');
    expect(store.story('s1')?['text'], 'Hello');
    expect(store.stats('s1')?['trips'], 3);
    expect(store.rides('s1').items.single.ride.id, 'r1');
    expect((store.mapGeoJson('s1')?['features'] as List), isNotEmpty);
    expect(await cache.read('stories/s1/detail'), isNotNull);
  });

  test(
    'upsertStory patches the list and invalidateStory drops the map',
    () async {
      await store.hydrate();
      store.upsertStory({'id': 's1', 'title': 'Alps By Bike'});
      expect(store.stories.single['title'], 'Alps By Bike');

      await store.ensureStory('s1');
      expect(store.mapGeoJson('s1'), isNotNull);
      await store.invalidateStory('s1', dropMap: true);
      expect(source.ensured, contains('s1'));
    },
  );

  test('removeStory drops list item and disk blobs', () async {
    await store.ensureStory('s1');
    store.setList([
      {'id': 's1', 'title': 'Alps'},
    ]);
    await store.removeStory('s1');
    expect(store.stories, isEmpty);
    expect(store.story('s1'), isNull);
    expect(await cache.read('stories/s1/detail'), isNull);
    expect(await cache.read('stories/s1/map'), isNull);
  });
}
