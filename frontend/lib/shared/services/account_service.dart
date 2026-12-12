import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_app_check/lfd_app_check.dart';

import '../../core/config/web_firebase_config.dart';
import 'auth_service.dart';
import 'profile_api_service.dart';

/// Google sign-in on Android needs the OAuth web client of the
/// cycletravels-lfd Firebase project (client_type 3 in google-services.json).
const _googleWebClientId =
    '1018478941985-nr193tjdhrhe9554tis60l24n65ni1j3.apps.googleusercontent.com';

/// Sign-in and the Account tab, on the shared `lfd_account` package
/// (learnfromdata shared/account/SPEC.md). Firebase holds every credential;
/// [AuthService] keeps the app session the backend hands out.
class AccountService {
  static AccountController? _controller;

  /// The account controller. Only valid after [init] returned true.
  static AccountController get controller => _controller!;

  /// Whether Firebase sign-in works on this platform (iOS, Android, and the
  /// web app when its build has the Firebase web config).
  static bool get available => _controller != null;

  /// Starts Firebase and renews the app session from the Firebase user
  /// (SPEC.md Session): signed out without one, a fresh 7-day session with one.
  static Future<bool> init() async {
    if (kIsWeb) {
      if (WebFirebaseConfig.options == null) return false;
    } else if (!(Platform.isIOS || Platform.isAndroid)) {
      return false;
    }
    try {
      if (kIsWeb) {
        // No App Check on the web: it sends no token (report mode only).
        await Firebase.initializeApp(options: WebFirebaseConfig.options);
      } else {
        await Firebase.initializeApp();
        // App Check (learnfromdata shared/app_check/SPEC.md); never throws.
        await LfdAppCheck.activate();
      }
    } catch (error) {
      debugPrint('Firebase init failed: $error');
      return false;
    }
    _controller = AccountController(
      backend: CycleAccountBackend(),
      methods: {
        SignInMethod.password,
        SignInMethod.google,
        if (!kIsWeb && Platform.isIOS) SignInMethod.apple,
      },
      googleServerClientId: _googleWebClientId,
    );
    await _controller!.refreshSession();
    return true;
  }

  /// Ends the Firebase and the app session.
  static Future<void> signOut() async {
    final controller = _controller;
    if (controller == null) {
      await AuthService.logout();
    } else {
      await controller.signOut();
    }
  }
}

/// The four backend calls `lfd_account` needs.
class CycleAccountBackend implements AccountBackend {
  CycleAccountBackend({ProfileApiService? api})
    : _api = api ?? ProfileApiService();

  final ProfileApiService _api;

  @override
  Future<void> signedIn(String firebaseIdToken) async {
    final Map<String, dynamic> profile;
    try {
      profile = await _api.signInWithFirebase(firebaseIdToken);
    } on SignInRefusedException {
      throw const AccountException(AccountError.unknown, 'Please sign in again.');
    } on EmailInUseException {
      throw const AccountException(
        AccountError.emailInUse,
        'This email already has an account. Sign in with your original '
        'method, then link this one in Account settings.',
      );
    }
    await AuthService.login(
      profile['id']?.toString() ?? '',
      accessToken: profile['access_token']?.toString(),
      profile: profile,
    );
  }

  @override
  Future<void> signedOut() => AuthService.logout();

  @override
  Future<void> deleteData() => _api.deleteAccountData();

  @override
  Future<void> deleteAccount() => _api.deleteAccount();
}

/// One readable line for any failure from sign-in or the Account tab.
String accountErrorMessage(Object error) {
  if (error is AccountException) return error.message;
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}
