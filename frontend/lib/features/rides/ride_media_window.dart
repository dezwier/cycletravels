/// Inclusive capture window for photos and videos taken during a ride.
class RideMediaWindow {
  const RideMediaWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime at) {
    final local = at.toLocal();
    return !local.isBefore(start) && !local.isAfter(end);
  }
}

/// Local start and end of the ride, including pauses.
///
/// [elapsedS] is total time. [durationS] is moving time. The window uses the
/// longer of the two so photos taken while stopped still match the ride.
RideMediaWindow? rideMediaWindow({
  DateTime? startedAt,
  int? durationS,
  int? elapsedS,
}) {
  final seconds = _spanSeconds(durationS, elapsedS);
  if (startedAt == null || seconds == null) return null;
  final start = startedAt.toLocal();
  return RideMediaWindow(
    start: start,
    end: start.add(Duration(seconds: seconds)),
  );
}

int? _spanSeconds(int? durationS, int? elapsedS) {
  final moving = durationS != null && durationS > 0 ? durationS : null;
  final elapsed = elapsedS != null && elapsedS > 0 ? elapsedS : null;
  if (moving == null) return elapsed;
  if (elapsed == null) return moving;
  return elapsed > moving ? elapsed : moving;
}
