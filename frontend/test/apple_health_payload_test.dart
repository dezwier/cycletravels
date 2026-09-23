import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/health/apple_health_payload.dart';

void main() {
  test('cycling workout type matches common HealthKit names', () {
    expect(isCyclingWorkoutType('CYCLING'), isTrue);
    expect(isCyclingWorkoutType('mountainBiking'), isTrue);
    expect(isCyclingWorkoutType('RUNNING'), isFalse);
  });

  test('samples attach only to the overlapping workout', () {
    final morning = AppleHealthWorkoutDraft(
      externalId: 'hk:1',
      name: 'Morning',
      startedAt: DateTime.utc(2024, 6, 1, 8),
      durationS: 3600,
    );
    final evening = AppleHealthWorkoutDraft(
      externalId: 'hk:2',
      name: 'Evening',
      startedAt: DateTime.utc(2024, 6, 1, 18),
      durationS: 1800,
    );
    final attached = attachSamplesToWorkouts(
      workouts: [morning, evening],
      heartRates: [
        AppleHealthSample(time: DateTime.utc(2024, 6, 1, 8, 10), value: 140),
        AppleHealthSample(time: DateTime.utc(2024, 6, 1, 18, 5), value: 150),
      ],
      powers: [
        AppleHealthSample(time: DateTime.utc(2024, 6, 1, 8, 12), value: 220),
      ],
    );
    expect(attached.first.hrSamples.single.value, 140);
    expect(attached.first.powerSamples.single.value, 220);
    expect(attached.last.hrSamples.single.value, 150);
    expect(attached.last.powerSamples, isEmpty);
    expect(attached.first.toJson()['hr_samples'], isNotEmpty);
  });

  test('sample window stays on the workout', () {
    final start = DateTime.utc(2024, 6, 1, 8);
    final window = workoutSampleWindow(start, 3600);
    expect(window.start, start.subtract(const Duration(seconds: 15)));
    expect(window.end, start.add(const Duration(seconds: 3630)));
    expect(window.start.isAfter(DateTime.utc(2015)), isTrue);
  });

  test('upload payload caps route and heart-rate samples', () {
    final start = DateTime.utc(2024, 6, 1, 8);
    final workout = AppleHealthWorkoutDraft(
      externalId: 'hk:1',
      name: 'Long',
      startedAt: start,
      durationS: 7200,
      points: [
        for (var i = 0; i < 2000; i++)
          AppleHealthPoint(lat: 51 + i * 0.0001, lng: 4, time: start.add(Duration(seconds: i))),
      ],
      hrSamples: [
        for (var i = 0; i < 2000; i++)
          AppleHealthSample(time: start.add(Duration(seconds: i)), value: 120 + (i % 40)),
      ],
    );
    final capped = prepareWorkoutUpload(workout.toJson());
    expect((capped['points'] as List).length, lessThanOrEqualTo(maxRoutePoints));
    expect((capped['points'] as List).length, greaterThanOrEqualTo(2));
    expect((capped['hr_samples'] as List).length, lessThanOrEqualTo(maxSensorSamples));
    expect((capped['points'] as List).first['lat'], workout.points.first.lat);
    expect((capped['points'] as List).last['lat'], workout.points.last.lat);
  });
}
