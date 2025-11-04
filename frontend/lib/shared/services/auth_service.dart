class AuthService {
  static bool _isLoggedIn = false;
  static String? _userId;

  static bool get isLoggedIn => _isLoggedIn;
  static String? get userId => _userId;

  static void login(String userId) {
    _isLoggedIn = true;
    _userId = userId;
  }

  static void logout() {
    _isLoggedIn = false;
    _userId = null;
  }

  static void setLoggedIn(bool value, [String? id]) {
    _isLoggedIn = value;
    _userId = id;
  }
}

