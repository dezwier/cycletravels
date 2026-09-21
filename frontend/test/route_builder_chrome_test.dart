import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_builder_chrome.dart';

void main() {
  testWidgets('shows round Settings, Save, and Close actions', (tester) async {
    var settings = 0;
    var save = 0;
    var close = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RouteBuilderChrome(
                onSettings: () => settings++,
                onSave: () => save++,
                onClose: () => close++,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('SAVE'), findsOneWidget);
    expect(find.text('CLOSE'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.tap(find.byTooltip('Save'));
    await tester.tap(find.byTooltip('Close'));
    expect(settings, 1);
    expect(save, 1);
    expect(close, 1);
  });
}
