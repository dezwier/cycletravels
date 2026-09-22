import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/track_combine.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';

void main() {
  test('combines ride profiles end to end', () {
    final combined = combineElevationProfiles([
      const [
        ElevationSample(distanceM: 0, elevationM: 10, surface: 'paved'),
        ElevationSample(distanceM: 100, elevationM: 20, surface: 'paved'),
      ],
      const [
        ElevationSample(distanceM: 0, elevationM: 20, surface: 'gravel'),
        ElevationSample(distanceM: 50, elevationM: 15, surface: 'gravel'),
      ],
    ]);
    expect(combined.first.distanceM, 0);
    expect(combined.first.elevationM, 10);
    expect(combined.last.distanceM, 150);
    expect(combined.last.surface, 'gravel');
  });

  test('merges surface mixes by distance', () {
    final mix = combineSurfaceMixes([
      const [SurfaceShare(surface: 'paved', distanceM: 100, fraction: 1)],
      const [
        SurfaceShare(surface: 'paved', distanceM: 100, fraction: 0.5),
        SurfaceShare(surface: 'gravel', distanceM: 100, fraction: 0.5),
      ],
    ]);
    expect(mix, hasLength(2));
    expect(mix.first.surface, 'paved');
    expect(mix.first.fraction, closeTo(2 / 3, 0.01));
    expect(mix.last.surface, 'gravel');
    expect(mix.last.fraction, closeTo(1 / 3, 0.01));
  });
}
