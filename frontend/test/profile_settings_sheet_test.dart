import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/profiles/profile_settings_sheet.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:cycle_travels/shared/services/theme_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.logout();
  });

  Future<void> openSheet(
    WidgetTester tester, {
    Map<String, dynamic>? profile,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ProfileSettingsSheet.show(
                context,
                themeService: ThemeService(),
                profile: profile,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('settings sheet shows App, Integrations, and Account tabs', (
    tester,
  ) async {
    await openSheet(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('App'), findsOneWidget);
    expect(find.text('Integrations'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Place labels'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('account tab asks guests to sign in and hides save', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(
      find.text('Sign in to edit your name, username, and profile photo.'),
      findsOneWidget,
    );
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('logged-in account tab shows profile fields and save', (
    tester,
  ) async {
    await AuthService.login('user-1', accessToken: 'token');
    await openSheet(
      tester,
      profile: {
        'user': 'rider',
        'full_name': 'Alex Rider',
        'email': 'alex@example.com',
        'location': 'Ghent',
        'bio': 'On a bike',
      },
    );
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Bio'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Alex Rider'), findsOneWidget);
  });
}
