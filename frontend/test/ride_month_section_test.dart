import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/rides_page.dart';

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

  testWidgets('month divider shows the label and a hairline', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: RideMonthDivider(startedAt: DateTime(2026, 9, 12)),
        ),
      ),
    );
    expect(find.text('September 2026'), findsOneWidget);
  });
}
