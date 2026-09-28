import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/detail_map_view.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';
import 'package:cycle_travels/features/routes/surface_mix_chart.dart';
import 'package:cycle_travels/features/stories/story_catalog_store.dart';
import 'package:cycle_travels/features/stories/story_detail_page.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/shared/widgets/detail_screen_style.dart';

class _FakeStorySource implements StoryCatalogSource {
  @override
  Future<List<Map<String, dynamic>>> getAllStories() async => const [];

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async => {
    'id': storyId,
    'title': 'Alps',
  };

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async => {
    'trips': 1,
    'km': 12,
    'elevation_m': 400,
    'days': 1,
    'duration_s': 3600,
    'avg_kmh': 12,
  };

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    return {
      'items': [
        {'id': 'r1', 'name': 'Day 1', 'distance_m': 12000, 'elevation_m': 400},
      ],
      'total': 1,
    };
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async => {
    'type': 'FeatureCollection',
    'features': [],
  };
}

void main() {
  testWidgets('travel screen shows elevation and surface cards', (
    tester,
  ) async {
    final previous = StoryCatalogStore.instance;
    final store = StoryCatalogStore.forTest(
      cache: AppCache.memory(),
      source: _FakeStorySource(),
    );
    StoryCatalogStore.instance = store;
    addTearDown(() => StoryCatalogStore.instance = previous);
    await store.ensureStory('s1');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDetailPage(
            storyId: 's1',
            initialStoryData: const {'id': 's1', 'title': 'Alps'},
            trackLoader: ({required id, required isRoute}) async {
              return const TrackDetail(
                id: 'r1',
                kind: 'ride',
                name: 'Day 1',
                elevationProfile: [
                  ElevationSample(
                    distanceM: 0,
                    elevationM: 10,
                    surface: 'paved',
                  ),
                  ElevationSample(
                    distanceM: 1000,
                    elevationM: 40,
                    surface: 'paved',
                  ),
                ],
                surfaceMix: [
                  SurfaceShare(surface: 'paved', distanceM: 1000, fraction: 1),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Alps'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Day 1'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byType(ElevationProfileChart), findsOneWidget);
    expect(find.byType(DetailSectionCard), findsNWidgets(2));
    expect(find.text('Elevation profile'), findsOneWidget);
    expect(find.text('Surface'), findsOneWidget);
    expect(find.byType(SurfaceMixChart), findsOneWidget);
    expect(find.text('Paved'), findsOneWidget);
    expect(find.text('Day 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Elevation profile')).dy,
      lessThan(tester.getTopLeft(find.text('Surface')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Surface')).dy,
      lessThan(tester.getTopLeft(find.text('Day 1')).dy),
    );
  });

  testWidgets('tapping a ride opens that ride and keeps the full elevation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previous = StoryCatalogStore.instance;
    final store = StoryCatalogStore.forTest(
      cache: AppCache.memory(),
      source: _TwoRideSource(),
    );
    StoryCatalogStore.instance = store;
    addTearDown(() => StoryCatalogStore.instance = previous);
    await store.ensureStory('s1');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDetailPage(
            storyId: 's1',
            initialStoryData: const {'id': 's1', 'title': 'Alps'},
            trackLoader: ({required id, required isRoute}) async {
              if (id == 'r2') {
                return const TrackDetail(
                  id: 'r2',
                  kind: 'ride',
                  name: 'Day 2',
                  coordinates: [
                    [5.0, 52.0],
                    [5.1, 52.0],
                  ],
                  elevationProfile: [
                    ElevationSample(distanceM: 0, elevationM: 80),
                    ElevationSample(distanceM: 400, elevationM: 90),
                  ],
                );
              }
              return const TrackDetail(
                id: 'r1',
                kind: 'ride',
                name: 'Day 1',
                coordinates: [
                  [4.0, 51.0],
                  [4.1, 51.0],
                ],
                elevationProfile: [
                  ElevationSample(distanceM: 0, elevationM: 10),
                  ElevationSample(distanceM: 1000, elevationM: 40),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.drag(
      find.byKey(const ValueKey('map-detail-sheet-handle')),
      const Offset(0, -1400),
    );
    await tester.pumpAndSettle();
    final before = tester
        .widget<ElevationProfileChart>(find.byType(ElevationProfileChart))
        .samples;
    expect(before.last.distanceM, greaterThan(1000));

    await tester.scrollUntilVisible(
      find.text('Day 2'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Day 2'));
    await tester.pumpAndSettle();

    expect(TrackDetailRequest.item?.ride.id, 'r2');
    expect(TrackDetailRequest.isRoute, isFalse);
    await tester.scrollUntilVisible(
      find.byType(ElevationProfileChart),
      400,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    final after = tester
        .widget<ElevationProfileChart>(find.byType(ElevationProfileChart))
        .samples;
    expect(after.last.distanceM, before.last.distanceM);
    expect(after.any((sample) => sample.elevationM < 80), isTrue);
  });

  testWidgets('elevation and map include rides hidden from the card list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previous = StoryCatalogStore.instance;
    final store = StoryCatalogStore.forTest(
      cache: AppCache.memory(),
      source: _PagedRideSource(),
    );
    StoryCatalogStore.instance = store;
    addTearDown(() => StoryCatalogStore.instance = previous);
    await store.ensureStory('s1');

    DetailMapView? map;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDetailPage(
            storyId: 's1',
            initialStoryData: const {'id': 's1', 'title': 'Alps'},
            onMapChanged: (view) => map = view,
            activitiesLoader:
                ({required storyId, int limit = 100, String? cursor}) async {
                  expect(cursor, 'page-2');
                  return {
                    'items': [
                      {
                        'id': 'r6',
                        'name': 'Day 6',
                    'min_lng': 20,
                    'max_lng': 21,
                    'min_lat': 40,
                    'max_lat': 41,
                    'preview': [
                      [20.0, 40.0],
                      [21.0, 41.0],
                    ],
                  },
                    ],
                    'total': 6,
                  };
                },
            trackLoader: ({required id, required isRoute}) async {
              final start = id == 'r6' ? 200.0 : 10.0;
              return TrackDetail(
                id: id,
                kind: 'ride',
                name: id,
                elevationProfile: [
                  ElevationSample(distanceM: 0, elevationM: start),
                  ElevationSample(distanceM: 1000, elevationM: start + 30),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Day 1'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('Day 6'), findsNothing);
    await tester.scrollUntilVisible(
      find.byType(ElevationProfileChart),
      400,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final samples = tester
        .widget<ElevationProfileChart>(find.byType(ElevationProfileChart))
        .samples;
    expect(samples.last.distanceM, greaterThan(5000));
    expect(samples.any((sample) => sample.elevationM >= 200), isTrue);
    expect(map?.fitBounds?.maxLng, greaterThanOrEqualTo(20));
  });

  testWidgets('map frames every activity line, including ones off the list', (
    tester,
  ) async {
    final previous = StoryCatalogStore.instance;
    final store = StoryCatalogStore.forTest(
      cache: AppCache.memory(),
      source: _FarLineSource(),
    );
    StoryCatalogStore.instance = store;
    addTearDown(() => StoryCatalogStore.instance = previous);
    await store.ensureStory('s1');

    DetailMapView? map;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDetailPage(
            storyId: 's1',
            initialStoryData: const {'id': 's1', 'title': 'Alps'},
            onMapChanged: (view) => map = view,
            trackLoader: ({required id, required isRoute}) async {
              return const TrackDetail(id: 'r1', kind: 'ride', name: 'Day 1');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(map?.fitBounds?.maxLng, greaterThanOrEqualTo(31));
    expect(map?.fitBounds?.minLng, lessThanOrEqualTo(4));
  });
}

class _TwoRideSource implements StoryCatalogSource {
  @override
  Future<List<Map<String, dynamic>>> getAllStories() async => const [];

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async => {
    'id': storyId,
    'title': 'Alps',
  };

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async => {'trips': 2};

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    return {
      'items': [
        {'id': 'r1', 'name': 'Day 1'},
        {'id': 'r2', 'name': 'Day 2'},
      ],
      'total': 2,
    };
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async => {
    'type': 'FeatureCollection',
    'features': [],
  };
}

class _PagedRideSource implements StoryCatalogSource {
  @override
  Future<List<Map<String, dynamic>>> getAllStories() async => const [];

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async => {
    'id': storyId,
    'title': 'Alps',
  };

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async => {'trips': 6};

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    if (cursor == 'page-2') {
      return {
        'items': [
          {
            'id': 'r6',
            'name': 'Day 6',
            'min_lng': 20,
            'max_lng': 21,
            'min_lat': 40,
            'max_lat': 41,
            'preview': [
              [20.0, 40.0],
              [21.0, 41.0],
            ],
          },
        ],
        'total': 6,
      };
    }
    return {
      'items': [
        for (var day = 1; day <= 5; day++)
          {
            'id': 'r$day',
            'name': 'Day $day',
            'min_lng': 4,
            'max_lng': 4.2,
            'min_lat': 51,
            'max_lat': 51.2,
            'preview': [
              [4.0, 51.0],
              [4.2, 51.2],
            ],
          },
      ],
      'next_cursor': 'page-2',
      'total': 6,
    };
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async => {
    'type': 'FeatureCollection',
    'features': [],
  };
}

class _FarLineSource implements StoryCatalogSource {
  @override
  Future<List<Map<String, dynamic>>> getAllStories() async => const [];

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async => {
    'id': storyId,
    'title': 'Alps',
  };

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async => {'trips': 2};

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    return {
      'items': [
        {
          'id': 'r1',
          'name': 'Day 1',
          'min_lng': 4,
          'max_lng': 4.2,
          'min_lat': 51,
          'max_lat': 51.2,
        },
      ],
      'total': 1,
    };
  }

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async => {
    'type': 'FeatureCollection',
    'features': [
      {
        'type': 'Feature',
        'id': 'far',
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [30.0, 10.0],
            [31.0, 10.5],
          ],
        },
      },
    ],
  };
}
