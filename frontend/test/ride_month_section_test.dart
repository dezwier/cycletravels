import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/rides_page.dart';
import 'package:cycle_travels/shared/widgets/catalog_screen_header.dart';

void main() {
  test('month headers use the local month name and year', () {
    expect(
      RideMonthSection.label(DateTime(2026, 9, 20)),
      'September 2026',
    );
    expect(RideMonthSection.label(DateTime(2026, 8, 1)), 'August 2026');
    expect(RideMonthSection.label(null), 'Undated');
  });

  test('a header appears at the first ride and when the month changes', () {
    expect(RideMonthSection.startsGroup(DateTime(2026, 9, 20), null), isTrue);
    expect(
      RideMonthSection.startsGroup(DateTime(2026, 9, 2), DateTime(2026, 9, 20)),
      isFalse,
    );
    expect(
      RideMonthSection.startsGroup(DateTime(2026, 8, 30), DateTime(2026, 9, 1)),
      isTrue,
    );
    expect(RideMonthSection.startsGroup(null, null), isTrue);
    expect(RideMonthSection.startsGroup(null, DateTime(2026, 9, 1)), isTrue);
  });

  testWidgets('month divider shows the label and the month totals', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: RideMonthDivider(
            startedAt: DateTime(2026, 9, 12),
            trailing: '4 rides · 238 km',
          ),
        ),
      ),
    );
    expect(find.text('September 2026'), findsOneWidget);
    expect(find.text('4 rides · 238 km'), findsOneWidget);
  });

  test('catalog totals use grouped counts, kilometres, and hours', () {
    expect(
      catalogSummary(
        count: 486,
        distanceM: 28420000,
        singular: 'ride',
        durationS: 1412 * 3600,
      ),
      '486 rides · 28,420 km · 1,412 h',
    );
    expect(
      catalogSummary(count: 4, distanceM: 238000, singular: 'ride'),
      '4 rides · 238 km',
    );
    expect(
      catalogSummary(
        count: 1,
        distanceM: 80000,
        singular: 'route',
        durationS: 3 * 3600,
      ),
      '1 route · 80 km · 3 h',
    );
  });
}
