import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shared/widgets/pulse_placeholder.dart';

void main() {
  testWidgets('pulse placeholder fills its parent and changes color', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 280,
            height: 180,
            child: PulsePlaceholder.map(),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(PulsePlaceholder)), const Size(280, 180));
    ColoredBox box() => tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(PulsePlaceholder),
        matching: find.byType(ColoredBox),
      ),
    );
    final first = box().color;
    await tester.pump(const Duration(milliseconds: 400));
    expect(box().color, isNot(first));
  });
}
