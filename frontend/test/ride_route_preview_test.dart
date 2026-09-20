import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_route_preview.dart';

void main() {
  test('painter keeps disjoint rides as separate paths', () {
    const size = Size(120, 80);
    final paths = RideRoutePainter.pathsFor(const [
      [
        [0.0, 0.0],
        [1.0, 1.0],
      ],
      [
        [10.0, 10.0],
        [11.0, 11.0],
      ],
    ], size);
    expect(paths, hasLength(2));

    Offset lastOf(Path path) {
      Offset? last;
      for (final metric in path.computeMetrics()) {
        last = metric.getTangentForOffset(metric.length)?.position;
      }
      return last!;
    }

    Offset firstOf(Path path) {
      return path.computeMetrics().first.getTangentForOffset(0)!.position;
    }

    expect(lastOf(paths.first) == firstOf(paths.last), isFalse);
  });

  testWidgets('legacy points still render a preview', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RideRoutePreview(
            points: [
              [4.0, 51.0],
              [4.1, 51.1],
            ],
          ),
        ),
      ),
    );
    expect(find.byType(RideRoutePreview), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
