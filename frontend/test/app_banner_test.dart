import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shared/widgets/app_banner.dart';

void main() {
  testWidgets('shows a top banner instead of a snackbar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => AppBanner.show(context, 'Sync started'),
                child: const Text('Notify'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Notify'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Sync started'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    AppBanner.hide();
    await tester.pump();
  });
}
