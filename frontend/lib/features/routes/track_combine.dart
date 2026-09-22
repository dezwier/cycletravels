import '../../shared/services/route_builder_api_service.dart';
import 'surface_style.dart';

/// Concatenate ride profiles along one distance axis.
List<ElevationSample> combineElevationProfiles(
  Iterable<List<ElevationSample>> profiles, {
  int maxSamples = 600,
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

List<ElevationSample> downsampleElevation(
  List<ElevationSample> samples,
  int maxSamples,
) {
  if (samples.length <= maxSamples) return samples;
  final step = (samples.length - 1) / (maxSamples - 1);
  return [
    for (var i = 0; i < maxSamples; i++)
      samples[(i * step).round().clamp(0, samples.length - 1)],
  ];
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
