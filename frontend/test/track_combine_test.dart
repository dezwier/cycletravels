import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/track_combine.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';

void main() {
  test('rides without an elevation profile still add their distance', () {
    final built = buildTravelElevation([
      (
        id: 'a',
        distanceM: 800000.0,
        profile: const [
          ElevationSample(distanceM: 0, elevationM: 10),
          ElevationSample(distanceM: 500000, elevationM: 40),
        ],
      ),
      (id: 'b', distanceM: 1615000.0, profile: const <ElevationSample>[]),
    ]);
    expect(built.series.last.distanceM, 2415000);
    expect(built.windows['b']!.first.distanceM, 800000);
    expect(built.windows['b']!.last.distanceM, 2415000);
  });

  test('a short profile stretches to the recorded travel total', () {
    const series = [
      ElevationSample(distanceM: 0, elevationM: 10),
      ElevationSample(distanceM: 3077000, elevationM: 40),
    ];
    final fitted = fitTravelElevationToTotal(series, const {}, 4692000);
    expect(fitted.series.last.distanceM, 4692000);
    expect(fitted.series.last.elevationM, 40);
  });

  test('recorded distance sets the combined axis length', () {
    final combined = combineElevationProfiles([
      alignElevationToDistance(const [
        ElevationSample(distanceM: 0, elevationM: 10),
        ElevationSample(distanceM: 1000, elevationM: 40),
      ], 800),
      alignElevationToDistance(const [
        ElevationSample(distanceM: 0, elevationM: 40),
        ElevationSample(distanceM: 500, elevationM: 12),
      ], 400),
    ]);
    expect(combined.last.distanceM, 1200);
    expect(combined.last.elevationM, 12);
    expect(combined[1].distanceM, 800);
  });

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

  test('a ride span slices the combined profile', () {
    const first = [
      ElevationSample(distanceM: 0, elevationM: 10),
      ElevationSample(distanceM: 100, elevationM: 30),
    ];
    const second = [
      ElevationSample(distanceM: 0, elevationM: 30),
      ElevationSample(distanceM: 50, elevationM: 12),
    ];
    final windows = rideElevationWindows([
      (id: 'a', samples: first),
      (id: 'b', samples: second),
    ]);
    final rideB = windows['b']!;
    expect(rideB.first.distanceM, 100);
    expect(rideB.first.elevationM, 30);
    expect(rideB.last.distanceM, 150);
    expect(rideB.last.elevationM, 12);
  });

  test('downsample keeps elevation peaks', () {
    final samples = [
      for (var i = 0; i <= 1000; i++)
        ElevationSample(
          distanceM: i.toDouble(),
          elevationM: i == 503 ? 100 : 10,
        ),
    ];
    final down = downsampleElevation(samples, 40);
    expect(down.length, lessThanOrEqualTo(40));
    expect(down.any((sample) => sample.elevationM == 100), isTrue);
    expect(down.first.distanceM, 0);
    expect(down.last.distanceM, 1000);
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
