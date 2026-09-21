import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/rides/ride_catalog_store.dart';
import 'package:cycle_travels/features/rides/rides_filter_store.dart';
import 'package:cycle_travels/features/rides/rides_page.dart';
import 'package:cycle_travels/features/stories/stories_page.dart';
import 'package:cycle_travels/features/stories/story_catalog_store.dart';
import 'package:cycle_travels/shared/cache/json_disk_cache.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';

class _EmptyRideSource implements RideCatalogSource {
  @override
  Future<Map<String, dynamic>> listActivities({
    int limit = 30,
    String? cursor,
    Map<String, dynamic>? filters,
  }) async {
    return {
      'items': [
        {'id': 'ride-1', 'name': 'Canal ride'},
      ],
      'total': 1,
    };
  }

  @override
  Future<Map<String, dynamic>> mapGeoJson({
    DateTime? after,
    Map<String, dynamic>? filters,
  }) async {
    return {'type': 'FeatureCollection', 'features': []};
  }
}

class _EmptyStorySource implements StoryCatalogSource {
  @override
  Future<List<Map<String, dynamic>>> getAllStories() async {
    return [
      {'id': 's1', 'title': 'Alps By Bike'},
    ];
  }

  @override
  Future<Map<String, dynamic>> getStory(String storyId) async => {
    'id': storyId,
    'title': 'Alps By Bike',
  };

  @override
  Future<Map<String, dynamic>> storyStats(String storyId) async => {'trips': 0};

  @override
  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async => {'items': [], 'total': 0};

  @override
  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async => {
    'type': 'FeatureCollection',
    'features': [],
  };
}

void main() {
  late JsonDiskCache disk;

  Future<void> installFakes({required bool loggedIn}) async {
    SharedPreferences.setMockInitialValues({});
    disk = JsonDiskCache.memory();
    final filters = RidesFilterStore()..ready = true;
    RideCatalogStore.instance = RideCatalogStore.forTest(
      disk: disk,
      source: _EmptyRideSource(),
      filters: filters,
    );
    StoryCatalogStore.instance = StoryCatalogStore.forTest(
      disk: disk,
      source: _EmptyStorySource(),
    );
    if (loggedIn) {
      await AuthService.login('user-1', accessToken: 'token');
    } else {
      await AuthService.logout();
    }
  }

  tearDown(() async {
    await AuthService.logout();
  });

  testWidgets('rides page with cached items has no opening spinner', (
    tester,
  ) async {
    await installFakes(loggedIn: true);
    const ride = {'id': 'ride-1', 'name': 'Canal ride'};
    await disk.write('users/user-1/rides/list_all', {
      'items': [ride],
      'total': 1,
    });
    RideCatalogStore.instance.list = RideListSnapshot.fromJson({
      'items': [ride],
      'total': 1,
    });
    RideCatalogStore.instance.listFetched = true;

    await tester.pumpWidget(MaterialApp(home: RidesPage(onViewRide: (_) {})));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Canal ride'), findsOneWidget);
  });

  testWidgets('stories page with cached items has no opening spinner', (
    tester,
  ) async {
    await installFakes(loggedIn: false);
    const story = {'id': 's1', 'title': 'Alps By Bike'};
    await disk.write('stories/list', {
      'items': [story],
    });
    StoryCatalogStore.instance.setList([story]);
    StoryCatalogStore.instance.listFetched = true;

    await tester.pumpWidget(const MaterialApp(home: StoriesPage()));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Alps By Bike'), findsOneWidget);
  });
}
