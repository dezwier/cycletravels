import 'package:cycle_travels/features/rides/ride_media_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2024, 6, 1, 8);

  test('uses the whole local day of the ride', () {
    final window = rideMediaWindow(startedAt: start, durationS: 3600)!;
    expect(window.contains(DateTime(2024, 6, 1)), isTrue);
    expect(window.contains(start), isTrue);
    expect(window.contains(DateTime(2024, 6, 1, 23, 59)), isTrue);
    expect(window.contains(DateTime(2024, 5, 31, 23, 59)), isFalse);
    expect(window.contains(DateTime(2024, 6, 2)), isFalse);
  });

  test('includes both days when the ride crosses midnight', () {
    final evening = DateTime(2024, 6, 1, 22);
    final window = rideMediaWindow(startedAt: evening, durationS: 4 * 3600)!;
    expect(window.contains(DateTime(2024, 6, 1)), isTrue);
    expect(window.contains(DateTime(2024, 6, 2, 23, 59)), isTrue);
    expect(window.contains(DateTime(2024, 5, 31, 23, 59)), isFalse);
    expect(window.contains(DateTime(2024, 6, 3)), isFalse);
  });

  test('a ride that ends at midnight stays on the start day', () {
    final evening = DateTime(2024, 6, 1, 22);
    final window = rideMediaWindow(startedAt: evening, durationS: 2 * 3600)!;
    expect(window.contains(DateTime(2024, 6, 1, 23, 59)), isTrue);
    expect(window.contains(DateTime(2024, 6, 2)), isFalse);
  });

  test('missing timestamps have no window', () {
    expect(rideMediaWindow(startedAt: null, durationS: 3600), isNull);
    expect(rideMediaWindow(startedAt: start, durationS: null), isNull);
    expect(rideMediaWindow(startedAt: start, durationS: 0), isNull);
  });

  test('a longer pause span can pull in the next day', () {
    final evening = DateTime(2024, 6, 1, 23);
    final window = rideMediaWindow(
      startedAt: evening,
      durationS: 30 * 60,
      elapsedS: 2 * 3600,
    )!;
    expect(window.contains(DateTime(2024, 6, 2, 12)), isTrue);
    expect(window.contains(DateTime(2024, 6, 3)), isFalse);
  });
}
