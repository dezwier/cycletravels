import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import 'apple_health_payload.dart';

abstract class AppleHealthCollector {
  Future<bool> isAvailable();

  Future<bool> requestAccess();

  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after});
}

class UnsupportedAppleHealthCollector implements AppleHealthCollector {
  const UnsupportedAppleHealthCollector();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> requestAccess() async => false;

  @override
  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({
    DateTime? after,
  }) async {
    return const [];
  }
}

bool get appleHealthSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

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
  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after}) {
    if (delegate != null) return delegate!(after: after);
    return _collect(after: after);
  }

  Future<List<AppleHealthWorkoutDraft>> _collect({DateTime? after}) async {
    final health = Health();
    await health.configure();
    final types = _types();
    final start = after ?? DateTime.utc(2015);
    final end = DateTime.now();
    final rows = await health.getHealthDataFromTypes(
      types: types,
      startTime: start,
      endTime: end,
    );
    final workouts = <AppleHealthWorkoutDraft>[];
    final routes = <_RouteDraft>[];
    final heartRates = <AppleHealthSample>[];
    final powers = <AppleHealthSample>[];
    for (final row in rows) {
      final typeName = row.type.name.toUpperCase();
      if (row.type == HealthDataType.WORKOUT_ROUTE) {
        final value = row.value;
        if (value is WorkoutRouteHealthValue && value.locations.isNotEmpty) {
          routes.add(
            _RouteDraft(
              start: value.locations.first.timestamp.toUtc(),
              end: value.locations.last.timestamp.toUtc(),
              points: [
                for (final location in value.locations)
                  AppleHealthPoint(
                    lat: location.latitude,
                    lng: location.longitude,
                    ele: location.altitude,
                    time: location.timestamp.toUtc(),
                  ),
              ],
            ),
          );
        }
        continue;
      }
      if (row.type == HealthDataType.WORKOUT) {
        final value = row.value;
        if (value is! WorkoutHealthValue) continue;
        final activity = value.workoutActivityType.name;
        if (!isCyclingWorkoutType(activity)) continue;
        final duration = row.dateTo.difference(row.dateFrom).inSeconds;
        workouts.add(
          AppleHealthWorkoutDraft(
            externalId: 'hk:${row.dateFrom.toUtc().millisecondsSinceEpoch}',
            name: _prettyWorkoutName(activity),
            startedAt: row.dateFrom.toUtc(),
            durationS: duration > 0 ? duration : 1,
            distanceM: _distanceMeters(value),
          ),
        );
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
    final withRoutes = [
      for (final workout in workouts)
        AppleHealthWorkoutDraft(
          externalId: workout.externalId,
          name: workout.name,
          startedAt: workout.startedAt,
          durationS: workout.durationS,
          distanceM: workout.distanceM,
          elevationM: workout.elevationM,
          sportType: workout.sportType,
          points: _routeFor(workout, routes),
        ),
    ];
    return attachSamplesToWorkouts(
      workouts: withRoutes,
      heartRates: heartRates,
      powers: powers,
    );
  }

  List<AppleHealthPoint> _routeFor(
    AppleHealthWorkoutDraft workout,
    List<_RouteDraft> routes,
  ) {
    final end = workout.startedAt.add(Duration(seconds: workout.durationS + 30));
    for (final route in routes) {
      if (route.start.isAfter(end) || route.end.isBefore(workout.startedAt)) {
        continue;
      }
      return route.points;
    }
    return const [];
  }

  List<HealthDataType> _types() {
    const wanted = {
      'WORKOUT',
      'HEART_RATE',
      'DISTANCE_CYCLING',
      'WORKOUT_ROUTE',
      'CYCLING_PEDALING_POWER',
      'CYCLING_POWER',
    };
    return [
      for (final type in HealthDataType.values)
        if (wanted.contains(type.name)) type,
    ];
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

class _RouteDraft {
  const _RouteDraft({
    required this.start,
    required this.end,
    required this.points,
  });

  final DateTime start;
  final DateTime end;
  final List<AppleHealthPoint> points;
}
