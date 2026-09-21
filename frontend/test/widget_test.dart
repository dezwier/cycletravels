import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/main.dart';

void main() {
  testWidgets('App shell shows guest HUD and catalog tabs', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('RIDES'), findsOneWidget);
    expect(find.text('TRAVELS'), findsOneWidget);
    expect(find.text('ROUTES'), findsOneWidget);
    expect(find.text('GUIDES'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.getTopLeft(find.text('RIDES')).dx <
          tester.getTopLeft(find.text('TRAVELS')).dx,
      isTrue,
    );
    expect(
      tester.getTopLeft(find.text('TRAVELS')).dx <
          tester.getTopLeft(find.text('ROUTES')).dx,
      isTrue,
    );
  });
}
