import 'dart:math' as math;

import '../../shared/services/route_builder_api_service.dart';
import 'surface_style.dart';

/// Fit a profile onto the ride's recorded distance.
///
/// Profile samples measure GPS haversine. Stat cards use the recorded
/// distance, which is what the axis should end on.
List<ElevationSample> alignElevationToDistance(
  List<ElevationSample> samples,
  double? recordedM,
) {
  if (samples.length < 2 || recordedM == null || recordedM <= 0) {
    return samples;
  }
  final origin = samples.first.distanceM;
  final span = samples.last.distanceM - origin;
  if (span < 1) return samples;
  final scale = recordedM / span;
  if ((scale - 1).abs() < 0.0005) return samples;
  return [
    for (final sample in samples)
      ElevationSample(
        distanceM: (sample.distanceM - origin) * scale,
        elevationM: sample.elevationM,
        surface: sample.surface,
      ),
  ];
}

/// One distance axis for a whole travel.
///
/// Every ride keeps its recorded length. A ride with no elevation samples
/// still occupies that length, so the axis matches the distance stat.
({List<ElevationSample> series, Map<String, List<ElevationSample>> windows})
buildTravelElevation(
  Iterable<({String id, double? distanceM, List<ElevationSample> profile})>
  rides,
) {
  final spans = <({String id, List<ElevationSample> samples})>[];
  var hold = 0.0;
  for (final ride in rides) {
    final aligned = alignElevationToDistance(ride.profile, ride.distanceM);
    final List<ElevationSample> span;
    if (aligned.length >= 2) {
      span = aligned;
      hold = aligned.last.elevationM;
    } else {
      final meters = ride.distanceM ?? 0;
      if (meters <= 0) continue;
      span = [
        ElevationSample(distanceM: 0, elevationM: hold),
        ElevationSample(distanceM: meters, elevationM: hold),
      ];
    }
    spans.add((id: ride.id, samples: span));
  }
  return (
    series: combineElevationProfiles([for (final span in spans) span.samples]),
    windows: rideElevationWindows(spans),
  );
}

/// Stretch a finished travel profile when it is short of the recorded total.
({List<ElevationSample> series, Map<String, List<ElevationSample>> windows})
fitTravelElevationToTotal(
  List<ElevationSample> series,
  Map<String, List<ElevationSample>> windows,
  double? totalM,
) {
  if (series.length < 2 || totalM == null || totalM <= 0) {
    return (series: series, windows: windows);
  }
  final end = series.last.distanceM;
  if (end < 1 || totalM <= end + 1000) {
    return (series: series, windows: windows);
  }
  final scale = totalM / end;
  ElevationSample stretch(ElevationSample sample) {
    return ElevationSample(
      distanceM: sample.distanceM * scale,
      elevationM: sample.elevationM,
      surface: sample.surface,
    );
  }

  return (
    series: [for (final sample in series) stretch(sample)],
    windows: {
      for (final entry in windows.entries)
        entry.key: [for (final sample in entry.value) stretch(sample)],
    },
  );
}

/// Concatenate ride profiles along one distance axis.
List<ElevationSample> combineElevationProfiles(
  Iterable<List<ElevationSample>> profiles, {
  int maxSamples = 1600,
}) {
  final out = <ElevationSample>[];
  var offset = 0.0;
  for (final samples in profiles) {
    if (samples.length < 2) continue;
    final start = samples.first.distanceM;
    for (final sample in samples) {
      out.add(
        ElevationSample(
          distanceM: offset + (sample.distanceM - start),
          elevationM: sample.elevationM,
          surface: sample.surface,
        ),
      );
    }
    offset = out.last.distanceM;
  }
  return downsampleElevation(out, maxSamples);
}

/// Each ride's own profile, shifted onto the combined distance axis.
Map<String, List<ElevationSample>> rideElevationWindows(
  Iterable<({String id, List<ElevationSample> samples})> profiles,
) {
  final windows = <String, List<ElevationSample>>{};
  var offset = 0.0;
  for (final profile in profiles) {
    final samples = profile.samples;
    if (samples.length < 2) continue;
    final origin = samples.first.distanceM;
    windows[profile.id] = [
      for (final sample in samples)
        ElevationSample(
          distanceM: offset + (sample.distanceM - origin),
          elevationM: sample.elevationM,
          surface: sample.surface,
        ),
    ];
    offset += samples.last.distanceM - origin;
  }
  return windows;
}

/// Keeps first/last plus min and max in each bucket so peaks stay visible.
List<ElevationSample> downsampleElevation(
  List<ElevationSample> samples,
  int maxSamples,
) {
  if (samples.length <= maxSamples) return samples;
  if (maxSamples < 3) return [samples.first, samples.last];
  final out = <ElevationSample>[samples.first];
  final innerCount = samples.length - 2;
  final buckets = math.max(1, (maxSamples - 2) ~/ 2);
  for (var b = 0; b < buckets; b++) {
    final start = 1 + (b * innerCount / buckets).floor();
    final end = 1 + ((b + 1) * innerCount / buckets).floor();
    if (start >= end || start >= samples.length - 1) continue;
    var minI = start;
    var maxI = start;
    for (var i = start; i < end && i < samples.length - 1; i++) {
      if (samples[i].elevationM < samples[minI].elevationM) minI = i;
      if (samples[i].elevationM > samples[maxI].elevationM) maxI = i;
    }
    final first = math.min(minI, maxI);
    final second = math.max(minI, maxI);
    if (out.length < maxSamples - 1) out.add(samples[first]);
    if (first != second && out.length < maxSamples - 1) {
      out.add(samples[second]);
    }
  }
  out.add(samples.last);
  return out;
}

List<SurfaceShare> combineSurfaceMixes(Iterable<List<SurfaceShare>> mixes) {
  final bySurface = <String, double>{};
  for (final mix in mixes) {
    for (final share in mix) {
      bySurface[share.surface] =
          (bySurface[share.surface] ?? 0) + share.distanceM;
    }
  }
  final total = bySurface.values.fold<double>(0, (sum, meters) => sum + meters);
  if (total <= 0) return const [];
  final seen = <String>{};
  final shares = <SurfaceShare>[];
  void add(String surface) {
    final meters = bySurface[surface];
    if (meters == null || meters <= 0 || seen.contains(surface)) return;
    seen.add(surface);
    shares.add(
      SurfaceShare(
        surface: surface,
        distanceM: meters,
        fraction: meters / total,
      ),
    );
  }

  for (final surface in SurfaceStyle.order) {
    add(surface);
  }
  for (final surface in bySurface.keys) {
    add(surface);
  }
  return shares;
}
