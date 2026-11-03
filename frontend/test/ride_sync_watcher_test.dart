import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/health/apple_health_collector.dart';
import 'package:cycle_travels/features/health/apple_health_payload.dart';
import 'package:cycle_travels/features/rides/ride_sync_watcher.dart';
import 'package:cycle_travels/shared/services/activity_api_service.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';

class _FakeApi extends ActivityApiService {
  DateTime? lastSynced;
  List<Map<String, dynamic>> ingested = [];
  List<Map<String, dynamic>> integrationsPayload = [
    {
      'account': {
        'provider': 'apple_health',
        'connected': true,
        'configured': true,
        'ride_count': 1,
      },
      'job': null,
    },
    {
      'account': {
        'provider': 'strava',
        'connected': true,
        'configured': true,
        'ride_count': 2,
      },
      'job': {
        'id': 'job-1',
        'status': 'completed',
        'imported_count': 50,
      },
    },
  ];

  @override
  Future<Map<String, dynamic>> getIntegrations() async {
    final list = <Map<String, dynamic>>[
      for (final item in integrationsPayload)
        {
          'account': Map<String, dynamic>.from(item['account'] as Map),
          'job': item['job'] == null
              ? null
              : Map<String, dynamic>.from(item['job'] as Map),
        },
    ];
    for (final item in list) {
      final account = item['account'] as Map<String, dynamic>;
      if (account['provider'] == 'apple_health') {
        account['last_synced_at'] = lastSynced?.toUtc().toIso8601String();
      }
    }
    return {'integrations': list};
  }

  @override
  Future<Map<String, dynamic>> refreshIntegrations() async => {'jobs': []};

  @override
  Future<Map<String, dynamic>> startSync(
    String provider, {
    String mode = 'delta',
  }) async {
    return {'provider': provider, 'status': 'pending', 'mode': mode};
  }

  @override
  Future<Map<String, dynamic>> ingestActivities(
    List<Map<String, dynamic>> activities, {
    String provider = 'apple_health',
  }) async {
    ingested.addAll(activities);
    return {'imported': activities.length, 'duplicates': 0};
  }
}

class _FakeHealth implements AppleHealthCollector {
  DateTime? lastAfter;
  List<AppleHealthWorkoutDraft> workouts;

  _FakeHealth(this.workouts);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after}) async {
    lastAfter = after;
    return workouts;
  }

  @override
  Stream<AppleHealthWorkoutDraft> streamWorkouts({DateTime? after}) async* {
    for (final workout in await collectWorkouts(after: after)) {
      yield workout;
    }
  }

  @override
  Future<void> startWatching(void Function() onChange) async {}

  @override
  void stopWatching() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('incremental Apple Health sync passes last_synced_at as after', () async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    final api = _FakeApi()..lastSynced = DateTime.utc(2026, 9, 20, 8);
    final health = _FakeHealth(const []);
    final watcher = RideSyncWatcher(api: api, health: health);
    await watcher.reload();
    await watcher.syncAppleHealth();
    expect(health.lastAfter, isNotNull);
    expect(health.lastAfter!.toUtc(), DateTime.utc(2026, 9, 20, 8));
    expect(watcher.healthJob?['message'], contains('Up to date'));
    watcher.dispose();
    await AuthService.logout();
  });

  test('full Apple Health resync omits after', () async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    final api = _FakeApi()..lastSynced = DateTime.utc(2026, 9, 20, 8);
    final health = _FakeHealth([
      AppleHealthWorkoutDraft(
        externalId: 'hk:1',
        name: 'Ride',
        startedAt: DateTime.utc(2026, 9, 21, 8),
        durationS: 1000,
      ),
    ]);
    final watcher = RideSyncWatcher(api: api, health: health);
    await watcher.reload();
    await watcher.syncAppleHealth(full: true);
    expect(health.lastAfter, isNull);
    expect(api.ingested, isNotEmpty);
    watcher.dispose();
    await AuthService.logout();
  });

  test('Strava sync with new job id refreshes when ride_count grows', () async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    final api = _FakeApi()
      ..integrationsPayload = [
        {
          'account': {
            'provider': 'strava',
            'connected': true,
            'configured': true,
            'ride_count': 2,
          },
          'job': {
            'id': 'job-1',
            'status': 'completed',
            'imported_count': 50,
          },
        },
      ];
    final watcher = RideSyncWatcher(api: api, health: _FakeHealth(const []));

    await watcher.reload();
    final before = RideMapRefresh.tick.value;

    // New completed job with a lower imported_count than the previous job,
    // but a higher ride_count — must still refresh the catalog.
    api.integrationsPayload = [
      {
        'account': {
          'provider': 'strava',
          'connected': true,
          'configured': true,
          'ride_count': 5,
        },
        'job': {
          'id': 'job-2',
          'status': 'completed',
          'imported_count': 3,
        },
      },
    ];
    await watcher.reload(silent: true);

    expect(RideMapRefresh.tick.value, greaterThan(before));
    watcher.dispose();
    await AuthService.logout();
  });
}
