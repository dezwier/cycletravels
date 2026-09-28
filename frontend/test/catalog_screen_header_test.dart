import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shared/widgets/catalog_screen_header.dart';

void main() {
  testWidgets('sync dial spins and ignores taps while busy', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatalogScreenHeader(
            title: 'Rides',
            subtitle: '12 rides · 40 km · 3 h',
            tabs: const ['Rides', 'Travels'],
            selectedTab: 0,
            onTabChanged: (_) {},
            actions: [
              CatalogHeaderAction(
                icon: Icons.sync_rounded,
                tooltip: 'Sync',
                busy: true,
                onPressed: () => tapped++,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
    expect(find.textContaining('\n'), findsNothing);
    await tester.tap(find.byTooltip('Sync'));
    expect(tapped, 0);
  });
}
