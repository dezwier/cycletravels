import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import 'apple_health_collector.dart';
import 'apple_health_payload.dart';

class HealthKitAppleHealthCollector implements AppleHealthCollector {
  HealthKitAppleHealthCollector({this.delegate});

  final Future<List<AppleHealthWorkoutDraft>> Function({DateTime? after})?
  delegate;

  @override
  Future<bool> isAvailable() async {
    if (delegate != null) return true;
    return appleHealthSupported;
  }

  @override
  Future<bool> requestAccess() async {
    if (delegate != null) return true;
    if (!appleHealthSupported) return false;
    final health = Health();
    await health.configure();
    final types = _types();
    if (types.isEmpty) return false;
    return health.requestAuthorization(types);
  }

  @override
  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after}) async {
    final workouts = <AppleHealthWorkoutDraft>[];
    await for (final workout in streamWorkouts(after: after)) {
      workouts.add(workout);
    }
    return workouts;
  }

  @override
  Stream<AppleHealthWorkoutDraft> streamWorkouts({DateTime? after}) async* {
    if (delegate != null) {
      for (final workout in await delegate!(after: after)) {
        yield workout;
      }
      return;
    }
    yield* _stream(after: after);
  }

  @override
  Future<void> startWatching(void Function() onChange) async {}

  @override
  void stopWatching() {}

  Stream<AppleHealthWorkoutDraft> _stream({DateTime? after}) async* {
    final health = Health();
    await health.configure();
    final start = after ?? DateTime.utc(2015);
    final end = DateTime.now();
    final workoutType = _typeNamed('WORKOUT');
    if (workoutType == null) return;
    final rows = await health.getHealthDataFromTypes(
      types: [workoutType],
      startTime: start,
      endTime: end,
    );
    for (final row in rows) {
      if (row.type != workoutType) continue;
      final value = row.value;
      if (value is! WorkoutHealthValue) continue;
      final activity = value.workoutActivityType.name;
      if (!isCyclingWorkoutType(activity)) continue;
      final duration = row.dateTo.difference(row.dateFrom).inSeconds;
      final workout = AppleHealthWorkoutDraft(
        externalId: 'hk:${row.dateFrom.toUtc().millisecondsSinceEpoch}',
        name: _prettyWorkoutName(activity),
        startedAt: row.dateFrom.toUtc(),
        durationS: duration > 0 ? duration : 1,
        distanceM: _distanceMeters(value),
      );
      try {
        yield await _withSamples(health, workout);
      } catch (error, stack) {
        debugPrint('Apple Health workout ${workout.externalId} skipped: $error\n$stack');
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<AppleHealthWorkoutDraft> _withSamples(
    Health health,
    AppleHealthWorkoutDraft workout,
  ) async {
    final window = workoutSampleWindow(workout.startedAt, workout.durationS);
    final types = _sampleTypes();
    if (types.isEmpty) {
      return _capped(workout);
    }
    final rows = await health.getHealthDataFromTypes(
      types: types,
      startTime: window.start,
      endTime: window.end,
    );
    final routes = <List<AppleHealthPoint>>[];
    final heartRates = <AppleHealthSample>[];
    final powers = <AppleHealthSample>[];
    for (final row in rows) {
      final typeName = row.type.name.toUpperCase();
      if (row.type == HealthDataType.WORKOUT_ROUTE) {
        final value = row.value;
        if (value is WorkoutRouteHealthValue && value.locations.isNotEmpty) {
          routes.add([
            for (final location in value.locations)
              AppleHealthPoint(
                lat: location.latitude,
                lng: location.longitude,
                ele: location.altitude,
                time: location.timestamp.toUtc(),
              ),
          ]);
        }
        continue;
      }
      final numeric = row.value;
      if (numeric is! NumericHealthValue) continue;
      if (typeName.contains('HEART')) {
        heartRates.add(
          AppleHealthSample(
            time: row.dateFrom.toUtc(),
            value: numeric.numericValue.toDouble(),
          ),
        );
      } else if (typeName.contains('POWER') || typeName.contains('WATT')) {
        powers.add(
          AppleHealthSample(
            time: row.dateFrom.toUtc(),
            value: numeric.numericValue.toDouble(),
          ),
        );
      }
    }
    final attached = attachSamplesToWorkouts(
      workouts: [
        AppleHealthWorkoutDraft(
          externalId: workout.externalId,
          name: workout.name,
          startedAt: workout.startedAt,
          durationS: workout.durationS,
          distanceM: workout.distanceM,
          elevationM: workout.elevationM,
          sportType: workout.sportType,
          points: routes.isEmpty ? const [] : routes.first,
        ),
      ],
      heartRates: heartRates,
      powers: powers,
    ).single;
    return _capped(attached);
  }

  AppleHealthWorkoutDraft _capped(AppleHealthWorkoutDraft workout) {
    final json = prepareWorkoutUpload(workout.toJson());
    return AppleHealthWorkoutDraft(
      externalId: workout.externalId,
      name: workout.name,
      startedAt: workout.startedAt,
      durationS: workout.durationS,
      distanceM: workout.distanceM,
      elevationM: workout.elevationM,
      sportType: workout.sportType,
      points: [
        for (final item in json['points'] as List)
          if (item is Map) _pointFromJson(Map<String, dynamic>.from(item)),
      ],
      hrSamples: [
        for (final item in json['hr_samples'] as List)
          if (item is Map) _sampleFromJson(Map<String, dynamic>.from(item)),
      ],
      powerSamples: [
        for (final item in json['power_samples'] as List)
          if (item is Map) _sampleFromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }

  AppleHealthPoint _pointFromJson(Map<String, dynamic> json) {
    return AppleHealthPoint(
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      ele: (json['ele'] as num?)?.toDouble(),
      time: json['time'] is String ? DateTime.tryParse(json['time'] as String) : null,
      hr: (json['hr'] as num?)?.toDouble(),
      power: (json['power'] as num?)?.toDouble(),
    );
  }

  AppleHealthSample _sampleFromJson(Map<String, dynamic> json) {
    return AppleHealthSample(
      time: DateTime.parse(json['t'] as String),
      value: (json['value'] as num).toDouble(),
    );
  }

  List<HealthDataType> _types() {
    const wanted = {
      'WORKOUT',
      'HEART_RATE',
      'WORKOUT_ROUTE',
      'CYCLING_PEDALING_POWER',
      'CYCLING_POWER',
    };
    return [
      for (final type in HealthDataType.values)
        if (wanted.contains(type.name)) type,
    ];
  }

  List<HealthDataType> _sampleTypes() {
    return [
      for (final type in _types())
        if (type.name != 'WORKOUT') type,
    ];
  }

  HealthDataType? _typeNamed(String name) {
    for (final type in HealthDataType.values) {
      if (type.name == name) return type;
    }
    return null;
  }

  double? _distanceMeters(WorkoutHealthValue value) {
    final raw = value.totalDistance;
    if (raw == null) return null;
    final unit = value.totalDistanceUnit;
    if (unit == HealthDataUnit.MILE) return raw * 1609.34;
    return raw.toDouble();
  }

  String _prettyWorkoutName(String activity) {
    final cleaned = activity.replaceAll('_', ' ').toLowerCase();
    if (cleaned.trim().isEmpty) return 'Ride';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}
