import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const _userIdKey = 'auth_user_id';

  static bool _isLoggedIn = false;
  static String? _userId;

  static bool get isLoggedIn => _isLoggedIn;
  static String? get userId => _userId;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final storedId = prefs.getString(_userIdKey);
    if (storedId != null && storedId.isNotEmpty) {
      _isLoggedIn = true;
      _userId = storedId;
    }
  }

  static Future<void> login(String userId) async {
    _isLoggedIn = userId.isNotEmpty;
    _userId = userId.isEmpty ? null : userId;
    await _persist();
  }

  static Future<void> logout() async {
    _isLoggedIn = false;
    _userId = null;
    await _persist();
  }

  static Future<void> setLoggedIn(bool value, [String? id]) async {
    _isLoggedIn = value && id != null && id.isNotEmpty;
    _userId = _isLoggedIn ? id : null;
    await _persist();
  }

  static Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_isLoggedIn && _userId != null) {
      await prefs.setString(_userIdKey, _userId!);
    } else {
      await prefs.remove(_userIdKey);
    }
  }
}
