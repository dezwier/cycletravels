import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/detail_map_view.dart';

void main() {
  const line = [
    [4.0, 50.0],
    [5.0, 51.0],
  ];
  const view = DetailMapView(lines: [line]);

  test('paints when the previous draw never landed', () {
    expect(
      detailMapNeedsPaint(previous: view, next: view, drawn: false),
      isTrue,
    );
  });

  test('skips a matching publish after a successful draw', () {
    expect(
      detailMapNeedsPaint(previous: view, next: view, drawn: true),
      isFalse,
    );
  });

  test('paints when the line itself changes', () {
    const next = DetailMapView(
      lines: [
        [
          [4.0, 50.0],
          [5.0, 51.0],
          [6.0, 52.0],
        ],
      ],
    );
    expect(
      detailMapNeedsPaint(previous: view, next: next, drawn: true),
      isTrue,
    );
  });
}
