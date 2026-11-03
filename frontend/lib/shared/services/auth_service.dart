import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const _userIdKey = 'auth_user_id';
  static const _tokenKey = 'auth_access_token';
  static const _profileKey = 'auth_profile_json';

  static final ValueNotifier<bool> loginListenable = ValueNotifier(false);

  static bool _isLoggedIn = false;
  static String? _userId;
  static String? _accessToken;
  static Map<String, dynamic>? _profile;

  static bool get isLoggedIn => _isLoggedIn;
  static String? get userId => _userId;
  static String? get accessToken => _accessToken;

  /// Last signed-in profile, available synchronously after [init].
  ///
  /// Loaded before the first frame so the map HUD and profile page can paint
  /// the rider immediately, then refresh from the network.
  static Map<String, dynamic>? get profile {
    final value = _profile;
    if (value == null) return null;
    return Map<String, dynamic>.from(value);
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final storedId = prefs.getString(_userIdKey);
    final storedToken = prefs.getString(_tokenKey);
    // A user id without a JWT cannot call authenticated APIs — treat as signed out.
    if (storedId != null &&
        storedId.isNotEmpty &&
        storedToken != null &&
        storedToken.isNotEmpty) {
      _isLoggedIn = true;
      _userId = storedId;
      _accessToken = storedToken;
      _profile = _readSnapshot(prefs.getString(_profileKey), storedId);
    } else {
      _isLoggedIn = false;
      _userId = null;
      _accessToken = null;
      _profile = null;
      if (storedId != null || storedToken != null) {
        await prefs.remove(_userIdKey);
        await prefs.remove(_tokenKey);
        await prefs.remove(_profileKey);
      }
    }
    loginListenable.value = _isLoggedIn;
  }

  static Future<void> login(
    String userId, {
    String? accessToken,
    Map<String, dynamic>? profile,
  }) async {
    final nextId = userId.isEmpty ? null : userId;
    final sameUser = nextId != null && nextId == _userId;
    _isLoggedIn = nextId != null;
    _userId = nextId;
    _accessToken = accessToken;
    if (profile != null) {
      _profile = _snapshotOf(profile);
    } else if (!sameUser) {
      _profile = null;
    }
    loginListenable.value = _isLoggedIn;
    await _persist();
  }

  /// Remember a profile fetched or edited while signed in.
  static Future<void> saveProfile(Map<String, dynamic> profile) async {
    if (!_isLoggedIn || _userId == null) return;
    final snapshot = _snapshotOf(profile);
    final id = snapshot['id']?.toString();
    if (id != null && id.isNotEmpty && id != _userId) return;
    _profile = snapshot;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(snapshot));
  }

  static Future<void> logout() async {
    _isLoggedIn = false;
    _userId = null;
    _accessToken = null;
    _profile = null;
    loginListenable.value = false;
    await _persist();
  }

  static Future<void> setLoggedIn(bool value, [String? id]) async {
    final nextId = value && id != null && id.isNotEmpty ? id : null;
    final sameUser = nextId != null && nextId == _userId;
    _isLoggedIn = nextId != null;
    _userId = nextId;
    if (!_isLoggedIn) _accessToken = null;
    if (!_isLoggedIn || !sameUser) _profile = null;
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
      final profile = _profile;
      if (profile != null) {
        await prefs.setString(_profileKey, jsonEncode(profile));
      } else {
        await prefs.remove(_profileKey);
      }
    } else {
      _profile = null;
      await prefs.remove(_userIdKey);
      await prefs.remove(_tokenKey);
      await prefs.remove(_profileKey);
    }
  }

  static Map<String, dynamic>? _readSnapshot(String? raw, String userId) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final profile = Map<String, dynamic>.from(decoded);
      final id = profile['id']?.toString();
      if (id != null && id.isNotEmpty && id != userId) return null;
      return profile;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _snapshotOf(Map<String, dynamic> profile) {
    final next = Map<String, dynamic>.from(profile);
    next.remove('access_token');
    next.remove('token_type');
    next.remove('password');
    try {
      final encoded = jsonDecode(jsonEncode(next));
      if (encoded is Map<String, dynamic>) return encoded;
      if (encoded is Map) return Map<String, dynamic>.from(encoded);
    } catch (_) {}
    return next;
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
