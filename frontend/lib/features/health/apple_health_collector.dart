import 'package:flutter/foundation.dart';

import 'apple_health_payload.dart';

abstract class AppleHealthCollector {
  Future<bool> isAvailable();

  Future<bool> requestAccess();

  Future<List<AppleHealthWorkoutDraft>> collectWorkouts({DateTime? after});

  /// One downsampled workout at a time so a long history is not held at once.
  Stream<AppleHealthWorkoutDraft> streamWorkouts({DateTime? after}) async* {
    for (final workout in await collectWorkouts(after: after)) {
      yield workout;
    }
  }

  Future<void> startWatching(void Function() onChange) async {}

  void stopWatching() {}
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

  @override
  Stream<AppleHealthWorkoutDraft> streamWorkouts({DateTime? after}) async* {}

  @override
  Future<void> startWatching(void Function() onChange) async {}

  @override
  void stopWatching() {}
}

bool get appleHealthSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

AppleHealthCollector createAppleHealthCollector() =>
    appleHealthCollectorFactory();

AppleHealthCollector Function() appleHealthCollectorFactory =
    () => const UnsupportedAppleHealthCollector();
