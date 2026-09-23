import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/health/apple_health_collector.dart';
import 'package:cycle_travels/features/health/apple_health_payload.dart';
import 'package:cycle_travels/features/profiles/ride_import_section.dart';
import 'package:cycle_travels/features/rides/ride_sync_watcher.dart';
import 'package:cycle_travels/shared/services/activity_api_service.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:cycle_travels/shared/widgets/app_card.dart';

class _FakeApi extends ActivityApiService {
  @override
  Future<Map<String, dynamic>> refreshIntegrations() async {
    return {'jobs': []};
  }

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
    return {'imported': 0, 'duplicates': 0};
  }

  @override
  Future<Map<String, dynamic>> getIntegrations() async {
    return {
      'integrations': [
        {
          'account': {
            'provider': 'strava',
            'connected': false,
            'configured': true,
            'ride_count': 0,
          },
        },
        {
          'account': {
            'provider': 'komoot',
            'connected': false,
            'configured': false,
            'ride_count': 0,
          },
        },
        {
          'account': {
            'provider': 'upload',
            'connected': false,
            'configured': true,
            'ride_count': 0,
          },
        },
        {
          'account': {
            'provider': 'apple_health',
            'connected': false,
            'configured': true,
            'ride_count': 0,
          },
        },
      ],
    };
  }
}

class _FakeHealth implements AppleHealthCollector {
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after}) async {
    return const [];
  }

  @override
  Stream<AppleHealthWorkoutDraft> streamWorkouts({DateTime? after}) async* {}

  @override
  Future<void> startWatching(void Function() onChange) async {}

  @override
  void stopWatching() {}
}

void main() {
  testWidgets('ride import lists Apple Health beside Strava and Komoot', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    final previous = RideSyncWatcher.instance;
    final watcher = RideSyncWatcher(api: _FakeApi());
    RideSyncWatcher.instance = watcher;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideImportSection(healthCollector: _FakeHealth()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Apple Health'), findsOneWidget);
    expect(find.text('Strava'), findsOneWidget);
    expect(find.text('Komoot'), findsOneWidget);
    expect(find.text('Manual upload'), findsOneWidget);
    expect(find.text('Other files'), findsNothing);
    expect(find.text('Available on iPhone'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Apple Health')).dy,
      lessThan(tester.getTopLeft(find.text('Strava')).dy),
    );
    expect(find.byType(OutlinedButton), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    watcher.dispose();
    RideSyncWatcher.instance = previous;
    await AuthService.logout();
  });

  testWidgets('connected platform shows progress copy and full resync', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    final previous = RideSyncWatcher.instance;
    final watcher = RideSyncWatcher(
      api: _ConnectedApi(),
      health: _FakeHealth(),
    );
    RideSyncWatcher.instance = watcher;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideImportSection(healthCollector: _FakeHealth()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Checking Strava for new rides'), findsOneWidget);
    expect(find.text('Full resync'), findsWidgets);
    expect(find.text('Manual upload'), findsOneWidget);
    final stravaCard = find.ancestor(
      of: find.text('Strava'),
      matching: find.byType(AppCard),
    );
    expect(
      find.descendant(of: stravaCard, matching: find.text('Upload')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    watcher.dispose();
    RideSyncWatcher.instance = previous;
    await AuthService.logout();
  });
}

class _ConnectedApi extends _FakeApi {
  @override
  Future<Map<String, dynamic>> getIntegrations() async {
    return {
      'integrations': [
        {
          'account': {
            'provider': 'strava',
            'connected': true,
            'configured': true,
            'display_name': 'Rider',
            'ride_count': 4,
            'last_synced_at': '2026-09-22T08:00:00Z',
          },
          'job': {
            'status': 'running',
            'phase': 'check',
            'mode': 'check',
            'message': 'Checking Strava for new rides',
            'imported_count': 0,
            'discovered_count': 0,
          },
        },
        {
          'account': {
            'provider': 'komoot',
            'connected': true,
            'configured': true,
            'ride_count': 1,
          },
        },
        {
          'account': {
            'provider': 'upload',
            'connected': false,
            'configured': true,
            'ride_count': 0,
          },
        },
        {
          'account': {
            'provider': 'apple_health',
            'connected': true,
            'configured': true,
            'ride_count': 2,
          },
        },
      ],
    };
  }
}
