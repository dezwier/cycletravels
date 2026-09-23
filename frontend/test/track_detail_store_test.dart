import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/routes/track_detail_store.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';

class _FakeTrackSource implements TrackDetailSource {
  _FakeTrackSource(this.detail);

  TrackDetail detail;
  int calls = 0;

  @override
  Future<TrackDetail> fetchDetail({
    required String id,
    required bool isRoute,
  }) async {
    calls += 1;
    return detail;
  }
}

TrackDetail _sample({required String name}) {
  return TrackDetail(
    id: 'ride-1',
    kind: 'ride',
    name: name,
    distanceM: 1200,
    elevationM: 40,
    coordinates: const [
      [4.0, 51.0],
      [4.1, 51.1],
    ],
    elevationProfile: const [
      ElevationSample(distanceM: 0, elevationM: 10, surface: 'paved'),
      ElevationSample(distanceM: 100, elevationM: 12, surface: 'gravel'),
    ],
    hrProfile: const [
      SensorSample(distanceM: 0, value: 140),
      SensorSample(distanceM: 100, value: 150),
    ],
    powerProfile: const [
      SensorSample(distanceM: 0, value: 180),
      SensorSample(distanceM: 100, value: 210),
    ],
    surfaceMix: const [
      SurfaceShare(surface: 'paved', distanceM: 50, fraction: 0.5),
      SurfaceShare(surface: 'gravel', distanceM: 50, fraction: 0.5),
    ],
  );
}

void main() {
  late AppCache cache;
  late _FakeTrackSource source;
  late TrackDetailStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = AppCache.memory();
    source = _FakeTrackSource(_sample(name: 'Network'));
    store = TrackDetailStore.forTest(cache: cache, source: source);
    await AuthService.login('user-1', accessToken: 'token');
  });

  tearDown(() async {
    store.dispose();
    await AuthService.logout();
  });

  test('TrackDetail json round-trips', () {
    final original = _sample(name: 'Canal');
    final restored = TrackDetail.fromJson(original.toJson());
    expect(restored.id, original.id);
    expect(restored.name, 'Canal');
    expect(restored.elevationProfile.first.surface, 'paved');
    expect(restored.hrProfile.last.value, 150);
    expect(restored.powerProfile.last.value, 210);
    expect(restored.surfaceMix.last.surface, 'gravel');
    expect(restored.coordinates.last, [4.1, 51.1]);
  });

  test('load hydrates disk then refreshes from the network', () async {
    await cache.write(
      'users/user-1/tracks/ride_ride-1',
      _sample(name: 'Cached').toJson(),
    );
    final names = <String>[];
    store.addListener(() {
      final detail = store.get('ride-1', isRoute: false);
      if (detail != null) names.add(detail.name);
    });
    final loaded = await store.load(id: 'ride-1', isRoute: false);
    expect(names.first, 'Cached');
    expect(loaded.name, 'Network');
    expect(source.calls, 1);
    expect(
      (await cache.read('users/user-1/tracks/ride_ride-1'))?['name'],
      'Network',
    );
  });

  test('load returns disk payload when the network fails', () async {
    await cache.write(
      'users/user-1/tracks/ride_ride-1',
      _sample(name: 'Cached').toJson(),
    );
    source.detail = _sample(name: 'Unused');
    final failing = _FailingTrackSource();
    final isolated = TrackDetailStore.forTest(cache: cache, source: failing);
    addTearDown(isolated.dispose);
    final loaded = await isolated.load(id: 'ride-1', isRoute: false);
    expect(loaded.name, 'Cached');
    expect(failing.calls, 1);
  });

  test('clearUser drops track keys for the signed-in rider', () async {
    await store.load(id: 'ride-1', isRoute: false);
    expect(await cache.read('users/user-1/tracks/ride_ride-1'), isNotNull);
    await store.clearUser();
    expect(store.get('ride-1', isRoute: false), isNull);
    expect(await cache.read('users/user-1/tracks/ride_ride-1'), isNull);
  });
}

class _FailingTrackSource implements TrackDetailSource {
  int calls = 0;

  @override
  Future<TrackDetail> fetchDetail({
    required String id,
    required bool isRoute,
  }) async {
    calls += 1;
    throw Exception('offline');
  }
}
