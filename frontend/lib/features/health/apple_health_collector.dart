import 'package:flutter/foundation.dart';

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

AppleHealthCollector createAppleHealthCollector() =>
    appleHealthCollectorFactory();

AppleHealthCollector Function() appleHealthCollectorFactory =
    () => const UnsupportedAppleHealthCollector();
