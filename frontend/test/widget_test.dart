import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/main.dart';

void main() {
  testWidgets('App shell shows guest HUD and catalog tabs', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('RIDES'), findsOneWidget);
    expect(find.text('ROUTES'), findsOneWidget);
    expect(find.text('TRAVELS'), findsNothing);
    expect(find.text('GUIDES'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.getTopLeft(find.text('RIDES')).dx <
          tester.getTopLeft(find.text('ROUTES')).dx,
      isTrue,
    );
    final bar = tester.getRect(find.byKey(const ValueKey('map-bottom-bar')));
    final screen = tester.getSize(find.byType(Scaffold).first);
    expect(bar.left, closeTo(16, 1));
    expect(bar.right, closeTo(screen.width - 16, 1));
  });
}
