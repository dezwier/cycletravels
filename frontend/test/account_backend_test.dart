import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/shared/services/account_service.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:cycle_travels/shared/services/profile_api_service.dart';

class _Api extends Mock implements ProfileApiService {}

void main() {
  late _Api api;
  late CycleAccountBackend backend;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.logout();
    api = _Api();
    backend = CycleAccountBackend(api: api);
  });

  test('signedIn stores the app session and profile', () async {
    when(() => api.signInWithFirebase('id-token')).thenAnswer(
      (_) async => {'id': 'p1', 'access_token': 'jwt', 'user': 'rider'},
    );
    await backend.signedIn('id-token');
    expect(AuthService.isLoggedIn, isTrue);
    expect(AuthService.userId, 'p1');
    expect(AuthService.accessToken, 'jwt');
    expect(AuthService.profile?['user'], 'rider');
    expect(AuthService.profile?.containsKey('access_token'), isFalse);
  });

  test('an email of another account is an emailInUse error', () async {
    when(
      () => api.signInWithFirebase(any()),
    ).thenThrow(const EmailInUseException());
    await expectLater(
      backend.signedIn('id-token'),
      throwsA(
        isA<AccountException>().having(
          (e) => e.error,
          'error',
          AccountError.emailInUse,
        ),
      ),
    );
    expect(AuthService.isLoggedIn, isFalse);
  });

  test('signedOut forgets the session', () async {
    await AuthService.login('p1', accessToken: 'jwt');
    await backend.signedOut();
    expect(AuthService.isLoggedIn, isFalse);
  });

  test('deletes call the account endpoints', () async {
    when(() => api.deleteAccountData()).thenAnswer((_) async {});
    when(() => api.deleteAccount()).thenAnswer((_) async {});
    await backend.deleteData();
    await backend.deleteAccount();
    verify(() => api.deleteAccountData()).called(1);
    verify(() => api.deleteAccount()).called(1);
  });
}
