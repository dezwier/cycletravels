import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/health/apple_health_collector.dart';
import 'package:cycle_travels/features/health/apple_health_payload.dart';
import 'package:cycle_travels/features/profiles/ride_import_section.dart';
import 'package:cycle_travels/features/rides/ride_sync_watcher.dart';
import 'package:cycle_travels/shared/services/activity_api_service.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';

class _FakeApi extends ActivityApiService {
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
    expect(find.text('Strava'), findsOneWidget);
    expect(find.text('Komoot'), findsOneWidget);
    expect(find.text('Apple Health'), findsOneWidget);
    expect(find.text('Available on iPhone'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    watcher.dispose();
    RideSyncWatcher.instance = previous;
    await AuthService.logout();
  });
}
