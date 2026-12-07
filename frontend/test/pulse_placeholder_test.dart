import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_ui/lfd_ui.dart';

import 'package:cycle_travels/core/themes/app_theme.dart';
import 'package:cycle_travels/theme/map_chrome_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('app theme pulses: square, map land colours ($brightness)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
          home: const Center(
            child: SizedBox(
              width: 280,
              height: 180,
              child: PulsePlaceholder.map(),
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(PulsePlaceholder)),
        const Size(280, 180),
      );
      BoxDecoration box() =>
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(PulsePlaceholder),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(box().borderRadius, BorderRadius.zero);
      expect(box().color, MapChromeTheme.mapLandFor(brightness));
      await tester.pump(const Duration(milliseconds: 400));
      expect(box().color, isNot(MapChromeTheme.mapLandFor(brightness)));
    });
  }
}
