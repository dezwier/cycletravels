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
}
