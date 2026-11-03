import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/shared/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.logout();
  });

  test('init restores the cached profile for the signed-in user', () async {
    SharedPreferences.setMockInitialValues({
      'auth_user_id': 'user-1',
      'auth_access_token': 'token',
      'auth_profile_json': jsonEncode({
        'id': 'user-1',
        'user': 'rider',
        'full_name': 'Alex Rider',
        'image_url': 'https://example.com/a.png',
        'location': 'Ghent',
      }),
    });

    await AuthService.init();

    expect(AuthService.isLoggedIn, isTrue);
    expect(AuthService.userId, 'user-1');
    expect(AuthService.profile?['full_name'], 'Alex Rider');
    expect(AuthService.profile?['image_url'], 'https://example.com/a.png');
  });

  test('init ignores a snapshot that belongs to someone else', () async {
    SharedPreferences.setMockInitialValues({
      'auth_user_id': 'user-1',
      'auth_access_token': 'token',
      'auth_profile_json': jsonEncode({
        'id': 'user-2',
        'full_name': 'Other Rider',
      }),
    });

    await AuthService.init();

    expect(AuthService.isLoggedIn, isTrue);
    expect(AuthService.profile, isNull);
  });

  test('init signs out when the access token is missing', () async {
    SharedPreferences.setMockInitialValues({
      'auth_user_id': 'user-1',
      'auth_profile_json': jsonEncode({
        'id': 'user-1',
        'full_name': 'Alex Rider',
      }),
    });

    await AuthService.init();

    expect(AuthService.isLoggedIn, isFalse);
    expect(AuthService.userId, isNull);
    expect(AuthService.accessToken, isNull);
    expect(AuthService.profile, isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auth_user_id'), isNull);
    expect(prefs.getString('auth_access_token'), isNull);
  });

  test('login stores the profile without secrets', () async {
    await AuthService.login(
      'user-1',
      accessToken: 'secret-token',
      profile: {
        'id': 'user-1',
        'full_name': 'Alex Rider',
        'access_token': 'secret-token',
        'token_type': 'bearer',
        'password': 'nope',
      },
    );

    expect(AuthService.profile?['full_name'], 'Alex Rider');
    expect(AuthService.profile?.containsKey('access_token'), isFalse);
    expect(AuthService.profile?.containsKey('password'), isFalse);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('auth_profile_json');
    expect(raw, isNotNull);
    expect(raw!.contains('secret-token'), isFalse);
    expect(raw.contains('Alex Rider'), isTrue);
    expect(prefs.getString('auth_access_token'), 'secret-token');
  });

  test('logout drops the cached profile', () async {
    await AuthService.login(
      'user-1',
      accessToken: 'token',
      profile: {'id': 'user-1', 'full_name': 'Alex Rider'},
    );

    await AuthService.logout();
    expect(AuthService.profile, isNull);
    expect(AuthService.isLoggedIn, isFalse);

    await AuthService.init();
    expect(AuthService.profile, isNull);
    expect(AuthService.isLoggedIn, isFalse);
  });
}
