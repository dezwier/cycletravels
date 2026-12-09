import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/profiles/profile_settings_sheet.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:lfd_account/lfd_account.dart' show AvatarPicker, LfdAvatar;
import 'package:lfd_settings/lfd_settings.dart';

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
                settings: AppSettings.fixed(themeMode: ThemeMode.light),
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

  testWidgets('settings sheet shows App, Profile, Account, Integrations tabs', (
    tester,
  ) async {
    await openSheet(tester);
    expect(find.text('Settings'), findsOneWidget);
    final tabs = tester.widgetList<Tab>(find.byType(Tab)).map((t) => t.text);
    expect(tabs, ['App', 'Profile', 'Account', 'Integrations']);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Place labels'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('profile tab asks guests to sign in and hides save', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(
      find.text('Sign in to edit your name, username, and avatar.'),
      findsOneWidget,
    );
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('logged-in profile tab shows profile fields and save', (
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
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Bio'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Alex Rider'), findsOneWidget);
  });

  testWidgets('profile tab shows the avatar and opens the picker', (
    tester,
  ) async {
    await AuthService.login('user-1', accessToken: 'token');
    await openSheet(
      tester,
      profile: {'id': 'user-1', 'user': 'rider', 'avatar': 'a07'},
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    final avatar = tester.widget<LfdAvatar>(find.byType(LfdAvatar).first);
    expect(avatar.id, 'a07');
    expect(avatar.seed, 'user-1');
    expect(find.byType(Image), findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-avatar')));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPicker), findsOneWidget);
  });

  testWidgets('save without a username asks for one', (tester) async {
    await AuthService.login('user-1', accessToken: 'token');
    await openSheet(tester, profile: {'user': 'rider'});
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Username'), ' ');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Username is required'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Username'), 'r');
    await tester.pump();
    expect(find.text('Username is required'), findsNothing);
  });

  testWidgets('account tab without Firebase says where it works', (
    tester,
  ) async {
    await AuthService.login('user-1', accessToken: 'token');
    await openSheet(tester, profile: {'user': 'rider'});
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(
      find.text('Account settings are available in the iOS and Android app.'),
      findsOneWidget,
    );
    expect(find.text('Save'), findsNothing);
  });
}
