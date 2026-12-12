import 'package:firebase_core/firebase_core.dart';

/// The web app's Firebase config (the cycletravels-lfd project's web app), from
/// `.dart_defines.json`. Not secret: every browser gets it. Without it the web
/// app shows only the example map (no sign-in).
class WebFirebaseConfig {
  WebFirebaseConfig._();

  static const _apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');

  static const _projectId = 'cycletravels-lfd';
  static const _senderId = '1018478941985';

  static FirebaseOptions? get options {
    if (_apiKey.isEmpty || _appId.isEmpty) return null;
    return const FirebaseOptions(
      apiKey: _apiKey,
      appId: _appId,
      messagingSenderId: _senderId,
      projectId: _projectId,
      authDomain: '$_projectId.firebaseapp.com',
    );
  }
}
