import 'package:cycle_travels/features/profiles/ride_stats.dart';
import 'package:cycle_travels/features/profiles/widgets/best_effort_cards.dart';
import 'package:cycle_travels/features/profiles/widgets/ride_evolution_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  setUp(() => Intl.defaultLocale = 'en_US');
  test('parses best efforts and evolution points', () {
    final payload = RideStatsPayload.fromJson({
      'this_year': {'km': 12},
      'best_efforts': {
        'longest': {
          'activity_id': 'long',
          'name': 'Far',
          'started_at': '2024-03-12T07:00:00',
          'distance_m': 186000,
        },
        'biggest': {
          'activity_id': 'big',
          'started_at': '2025-07-02T06:00:00',
          'elevation_m': 2410,
        },
        'fastest_20k': {
          'activity_id': 'fast',
          'started_at': '2026-05-02T09:00:00',
          'distance_m': 20000,
          'elapsed_s': 1200,
        },
        'km_7d': {
          'activity_id': 'week',
          'started_at': '2026-01-01T08:00:00',
          'days': 7,
          'km': 150,
          'ended_on': '2026-01-07',
        },
      },
      'evolution': [
        {
          'id': 'ride',
          'started_at': '2026-06-01T08:00:00',
          'distance_m': 36000,
          'elevation_m': 420,
          'avg_kmh': 36,
          'avg_hr': 120,
          'avg_power': 200,
        },
        {'id': '', 'started_at': '2026-06-02T08:00:00'},
      ],
    });

    expect(payload.bestEfforts.longest?.distanceM, 186000);
    expect(payload.bestEfforts.longest?.name, 'Far');
    expect(payload.bestEfforts.biggest?.elevationM, 2410);
    expect(payload.bestEfforts.fastest20k?.elapsedS, 1200);
    expect(payload.bestEfforts.fastest50k, isNull);
    expect(payload.bestEfforts.km7d?.km, 150);
    expect(payload.bestEfforts.km7d?.endedOn, DateTime(2026, 1, 7));
    expect(payload.bestEfforts.km30d, isNull);
    expect(payload.evolution, hasLength(1));
    expect(payload.evolution.single.avgHr, 120);
    expect(payload.evolution.single.avgKmh, 36);
    expect(formatEffortClock(1200), '20:00');
    expect(formatEffortClock(3723), '1:02:03');
  });

  test('missing highlights stay empty', () {
    final payload = RideStatsPayload.fromJson({
      'charts': {'today_doy': 1, 'years': [], 'heatmaps': []},
    });
    expect(payload.bestEfforts.longest, isNull);
    expect(payload.evolution, isEmpty);
  });

  testWidgets('effort cards and evolution chart render each y-axis', (
    tester,
  ) async {
    String? opened;
    final efforts = BestEfforts(
      longest: DistanceEffort(
        activityId: 'long',
        name: 'Far',
        startedAt: DateTime(2024, 3, 12),
        distanceM: 186000,
      ),
    );
    final points = [
      EvolutionPoint(
        id: 'a',
        startedAt: DateTime(2024, 1, 1),
        distanceM: 10000,
        elevationM: 100,
        avgKmh: 20,
        avgHr: 140,
        avgPower: 180,
      ),
      EvolutionPoint(
        id: 'b',
        startedAt: DateTime(2026, 6, 1),
        distanceM: 50000,
        elevationM: 0,
        avgKmh: 28,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              BestEffortCards(
                efforts: efforts,
                cardColor: Colors.white,
                onOpen:
                    ({required id, name, startedAt, distanceM, elevationM}) {
                      opened = id;
                    },
              ),
              RideEvolutionChart(
                points: points,
                onOpen:
                    ({required id, name, startedAt, distanceM, elevationM}) {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Longest ride'), findsOneWidget);
    expect(find.text('186 km'), findsOneWidget);
    expect(find.text('12 Mar 2024'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(6));
    expect(find.text('Length'), findsOneWidget);

    for (final label in ['Heart rate', 'Elevation', 'Power', 'Speed']) {
      await tester.tap(find.text(label));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await tester.tap(find.text('Longest ride'));
    expect(opened, 'long');

    await tester.tap(find.text('Biggest ride'));
    expect(opened, 'long');
  });
}
