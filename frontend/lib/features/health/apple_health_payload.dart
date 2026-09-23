class AppleHealthWorkoutDraft {
  const AppleHealthWorkoutDraft({
    required this.externalId,
    required this.name,
    required this.startedAt,
    required this.durationS,
    this.distanceM,
    this.elevationM,
    this.sportType = 'Ride',
    this.points = const [],
    this.hrSamples = const [],
    this.powerSamples = const [],
  });

  final String externalId;
  final String name;
  final DateTime startedAt;
  final int durationS;
  final double? distanceM;
  final double? elevationM;
  final String sportType;
  final List<AppleHealthPoint> points;
  final List<AppleHealthSample> hrSamples;
  final List<AppleHealthSample> powerSamples;

  Map<String, dynamic> toJson() {
    return {
      'external_id': externalId,
      'name': name,
      'sport_type': sportType,
      'started_at': startedAt.toUtc().toIso8601String(),
      'duration_s': durationS,
      if (distanceM != null) 'distance_m': distanceM,
      if (elevationM != null) 'elevation_m': elevationM,
      'points': [for (final point in points) point.toJson()],
      'hr_samples': [for (final sample in hrSamples) sample.toJson()],
      'power_samples': [for (final sample in powerSamples) sample.toJson()],
    };
  }
}

class AppleHealthPoint {
  const AppleHealthPoint({
    this.lat,
    this.lng,
    this.ele,
    this.time,
    this.hr,
    this.power,
  });

  final double? lat;
  final double? lng;
  final double? ele;
  final DateTime? time;
  final double? hr;
  final double? power;

  Map<String, dynamic> toJson() {
    return {
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (ele != null) 'ele': ele,
      if (time != null) 'time': time!.toUtc().toIso8601String(),
      if (hr != null) 'hr': hr,
      if (power != null) 'power': power,
    };
  }
}

class AppleHealthSample {
  const AppleHealthSample({required this.time, required this.value});

  final DateTime time;
  final double value;

  Map<String, dynamic> toJson() {
    return {'t': time.toUtc().toIso8601String(), 'value': value};
  }
}

const maxRoutePoints = 400;
const maxSensorSamples = 400;

class WorkoutSampleWindow {
  const WorkoutSampleWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

/// Sensor query bounds for one workout, with a small pad for route edges.
WorkoutSampleWindow workoutSampleWindow(DateTime startedAt, int durationS) {
  final duration = durationS < 0 ? 0 : durationS;
  return WorkoutSampleWindow(
    start: startedAt.subtract(const Duration(seconds: 15)),
    end: startedAt.add(Duration(seconds: duration + 30)),
  );
}

Map<String, dynamic> prepareWorkoutUpload(Map<String, dynamic> json) {
  return {
    ...json,
    'points': _capSamples(json['points'], maxRoutePoints),
    'hr_samples': _capSamples(json['hr_samples'], maxSensorSamples),
    'power_samples': _capSamples(json['power_samples'], maxSensorSamples),
  };
}

List<dynamic> _capSamples(dynamic raw, int cap) {
  if (raw is! List || raw.length <= cap) {
    return raw is List ? raw : const [];
  }
  if (cap < 2) return [raw.first, raw.last];
  final out = <dynamic>[raw.first];
  final inner = cap - 2;
  final span = raw.length - 1;
  for (var i = 1; i <= inner; i++) {
    final index = (i * span / (inner + 1)).round().clamp(1, raw.length - 2);
    final sample = raw[index];
    if (!identical(sample, out.last)) out.add(sample);
  }
  out.add(raw.last);
  return out;
}

bool isCyclingWorkoutType(String typeName) {
  final name = typeName.toUpperCase();
  return name.contains('CYCL') ||
      name.contains('BIKE') ||
      name.contains('BIKING') ||
      name.contains('SPIN') ||
      name == 'HANDCYCLING';
}

List<AppleHealthWorkoutDraft> attachSamplesToWorkouts({
  required List<AppleHealthWorkoutDraft> workouts,
  required List<AppleHealthSample> heartRates,
  required List<AppleHealthSample> powers,
}) {
  return [
    for (final workout in workouts)
      AppleHealthWorkoutDraft(
        externalId: workout.externalId,
        name: workout.name,
        startedAt: workout.startedAt,
        durationS: workout.durationS,
        distanceM: workout.distanceM,
        elevationM: workout.elevationM,
        sportType: workout.sportType,
        points: workout.points,
        hrSamples: [
          for (final sample in heartRates)
            if (_inWindow(sample.time, workout)) sample,
        ],
        powerSamples: [
          for (final sample in powers)
            if (_inWindow(sample.time, workout)) sample,
        ],
      ),
  ];
}

bool _inWindow(DateTime time, AppleHealthWorkoutDraft workout) {
  final start = workout.startedAt;
  final end = start.add(Duration(seconds: workout.durationS + 30));
  return !time.isBefore(start.subtract(const Duration(seconds: 15))) &&
      !time.isAfter(end);
}
