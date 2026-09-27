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

/// Local start and end of the ride. Missing or empty durations have no window.
RideMediaWindow? rideMediaWindow({DateTime? startedAt, int? durationS}) {
  if (startedAt == null || durationS == null || durationS <= 0) return null;
  final start = startedAt.toLocal();
  return RideMediaWindow(
    start: start,
    end: start.add(Duration(seconds: durationS)),
  );
}
