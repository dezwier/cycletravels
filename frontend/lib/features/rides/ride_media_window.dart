/// Inclusive capture window for photos and videos from a ride's days.
class RideMediaWindow {
  const RideMediaWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime at) {
    final local = at.toLocal();
    return !local.isBefore(start) && !local.isAfter(end);
  }
}

/// Local calendar days the ride occupies.
///
/// A ride that stays on one day uses that whole day. A ride that reaches the
/// next day uses both days, from midnight to midnight. [elapsedS] is total
/// time and [durationS] is moving time; the longer span decides the last day.
RideMediaWindow? rideMediaWindow({
  DateTime? startedAt,
  int? durationS,
  int? elapsedS,
}) {
  final seconds = _spanSeconds(durationS, elapsedS);
  if (startedAt == null || seconds == null) return null;
  final start = startedAt.toLocal();
  var finish = start.add(Duration(seconds: seconds));
  if (_isMidnight(finish) && finish.isAfter(start)) {
    finish = finish.subtract(const Duration(microseconds: 1));
  }
  return RideMediaWindow(
    start: DateTime(start.year, start.month, start.day),
    end: DateTime(finish.year, finish.month, finish.day, 23, 59, 59, 999, 999),
  );
}

bool _isMidnight(DateTime time) {
  return time.hour == 0 &&
      time.minute == 0 &&
      time.second == 0 &&
      time.millisecond == 0 &&
      time.microsecond == 0;
}

int? _spanSeconds(int? durationS, int? elapsedS) {
  final moving = durationS != null && durationS > 0 ? durationS : null;
  final elapsed = elapsedS != null && elapsedS > 0 ? elapsedS : null;
  if (moving == null) return elapsed;
  if (elapsed == null) return moving;
  return elapsed > moving ? elapsed : moving;
}
