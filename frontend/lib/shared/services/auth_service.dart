import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const _userIdKey = 'auth_user_id';
  static const _tokenKey = 'auth_access_token';

  static final ValueNotifier<bool> loginListenable = ValueNotifier(false);

  static bool _isLoggedIn = false;
  static String? _userId;
  static String? _accessToken;

  static bool get isLoggedIn => _isLoggedIn;
  static String? get userId => _userId;
  static String? get accessToken => _accessToken;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final storedId = prefs.getString(_userIdKey);
    final storedToken = prefs.getString(_tokenKey);
    if (storedId != null && storedId.isNotEmpty) {
      _isLoggedIn = true;
      _userId = storedId;
      _accessToken = storedToken;
    }
    loginListenable.value = _isLoggedIn;
  }

  static Future<void> login(String userId, {String? accessToken}) async {
    _isLoggedIn = userId.isNotEmpty;
    _userId = userId.isEmpty ? null : userId;
    _accessToken = accessToken;
    loginListenable.value = _isLoggedIn;
    await _persist();
  }

  static Future<void> logout() async {
    _isLoggedIn = false;
    _userId = null;
    _accessToken = null;
    loginListenable.value = false;
    await _persist();
  }

  static Future<void> setLoggedIn(bool value, [String? id]) async {
    _isLoggedIn = value && id != null && id.isNotEmpty;
    _userId = _isLoggedIn ? id : null;
    if (!_isLoggedIn) _accessToken = null;
    loginListenable.value = _isLoggedIn;
    await _persist();
  }

  static Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_isLoggedIn && _userId != null) {
      await prefs.setString(_userIdKey, _userId!);
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        await prefs.setString(_tokenKey, _accessToken!);
      } else {
        await prefs.remove(_tokenKey);
      }
    } else {
      await prefs.remove(_userIdKey);
      await prefs.remove(_tokenKey);
    }
  }
}

/// Bumped when imported rides change so the map can refresh.
class RideMapRefresh {
  static final ValueNotifier<int> tick = ValueNotifier(0);

  /// When true, the map may fetch only rides newer than the cache.
  static bool merge = false;

  static void notify({bool merge = false}) {
    RideMapRefresh.merge = merge;
    tick.value++;
  }
}

/// Bumped when stories change so list/detail/map caches can refresh.
class StoryCatalogRefresh {
  static final ValueNotifier<int> tick = ValueNotifier(0);

  static String? storyId;
  static bool dropMap = false;

  static void notify({String? storyId, bool dropMap = false}) {
    StoryCatalogRefresh.storyId = storyId;
    StoryCatalogRefresh.dropMap = dropMap;
    tick.value++;
  }
}
