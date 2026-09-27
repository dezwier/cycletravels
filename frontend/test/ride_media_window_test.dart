import 'package:cycle_travels/features/rides/ride_media_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2024, 6, 1, 8);

  test('includes the ride start and end', () {
    final window = rideMediaWindow(startedAt: start, durationS: 3600);
    expect(window, isNotNull);
    expect(window!.contains(start), isTrue);
    expect(window.contains(start.add(const Duration(minutes: 30))), isTrue);
    expect(window.contains(start.add(const Duration(hours: 1))), isTrue);
  });

  test('excludes photos outside the ride', () {
    final window = rideMediaWindow(startedAt: start, durationS: 3600)!;
    expect(
      window.contains(start.subtract(const Duration(seconds: 1))),
      isFalse,
    );
    expect(
      window.contains(start.add(const Duration(hours: 1, seconds: 1))),
      isFalse,
    );
  });

  test('missing timestamps have no window', () {
    expect(rideMediaWindow(startedAt: null, durationS: 3600), isNull);
    expect(rideMediaWindow(startedAt: start, durationS: null), isNull);
    expect(rideMediaWindow(startedAt: start, durationS: 0), isNull);
  });

  test('includes photos taken during pauses', () {
    final window = rideMediaWindow(
      startedAt: start,
      durationS: 3600,
      elapsedS: 5400,
    )!;
    expect(window.contains(start.add(const Duration(minutes: 75))), isTrue);
    expect(window.contains(start.add(const Duration(minutes: 90))), isTrue);
    expect(
      window.contains(start.add(const Duration(minutes: 90, seconds: 1))),
      isFalse,
    );
  });

  test('uses moving time when total time is missing', () {
    final window = rideMediaWindow(startedAt: start, durationS: 3600)!;
    expect(window.contains(start.add(const Duration(hours: 1))), isTrue);
    expect(
      window.contains(start.add(const Duration(hours: 1, seconds: 1))),
      isFalse,
    );
  });
}
