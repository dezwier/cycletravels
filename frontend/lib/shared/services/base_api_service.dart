import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:lfd_api/lfd_api.dart' as lfd;
import 'package:lfd_app_check/lfd_app_check.dart';
import '../../core/config/app_config.dart';
import 'account_service.dart';
import 'auth_service.dart';

/// Base class for API services with common functionality
abstract class BaseApiService {
  /// Every request goes through the shared lfd_api client (learnfromdata shared/api/SPEC.md):
  /// the user's token (unless skipAuth), retried reads, and a network ApiException when there
  /// is no answer. Services pass full URLs and keep their own status handling.
  static final lfd.ApiClient api = lfd.ApiClient(
    baseUrl: AppConfig.baseUrl,
    token: () => AuthService.accessToken,
    // App Check (learnfromdata shared/app_check/SPEC.md): proves the request comes from the app.
    headers: appCheckHeaders,
    // Syncs and uploads can take long: no timeout, as before.
    timeout: null,
    uploadTimeout: null,
  );

  static String get baseUrl {
    // Use the configured base URL from AppConfig
    // AppConfig.baseUrl: production, or the API_BASE_URL the build passes
    return AppConfig.baseUrl;
  }

  static Map<String, String> jsonHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      ...appCheckHeaders(),
    };
    final token = AuthService.accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// The user's token and the App Check token, for requests outside [api]
  /// (multipart uploads, image and video loads).
  static Map<String, String> authHeaders() {
    final headers = <String, String>{...appCheckHeaders()};
    final token = AuthService.accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Handle common HTTP errors and throw appropriate exceptions
  Exception handleError(http.Response response, String operation) {
    if (response.statusCode == 429) {
      // The API's own request limit (lfd-api), else Strava's.
      if (lfd.ApiException.fromResponse(response).code == 'rate_limited') {
        return Exception('Too many requests. Try again in a minute.');
      }
      return Exception(
        'Strava rate limit. Try again at the next :00/:15/:30/:45, or after midnight UTC.',
      );
    }
    try {
      final error = jsonDecode(response.body);
      final errorDetail = error['detail'];
      if (response.statusCode == 401 && _isExpiredSessionDetail(errorDetail)) {
        _logoutIfCurrentSessionFailed(response);
        return Exception('Session expired. Please sign in again.');
      }
      if (errorDetail is String) {
        return Exception(errorDetail);
      } else if (errorDetail is List && errorDetail.isNotEmpty) {
        final firstError = errorDetail[0];
        return Exception(firstError['msg'] ?? 'Validation error');
      }
      return Exception('Failed to $operation');
    } catch (e) {
      if (e is Exception) return e;
      return Exception(
        'Failed to $operation. Status: ${response.statusCode}. Response: ${response.body}',
      );
    }
  }

  /// Drop the session only when the token that failed is still the active one.
  ///
  /// Long media uploads can return 401 minutes later with a pre-login token;
  /// those must not sign out a user who already re-authenticated.
  static void _logoutIfCurrentSessionFailed(http.Response response) {
    final sent = _bearerFromResponse(response);
    final current = AuthService.accessToken;
    if (sent == null ||
        sent.isEmpty ||
        current == null ||
        current.isEmpty ||
        sent != current) {
      return;
    }
    AccountService.signOut();
  }

  static String? _bearerFromResponse(http.Response response) {
    final headers = response.request?.headers;
    if (headers == null) return null;
    final auth = headers['authorization'];
    if (auth == null || auth.isEmpty) return null;
    final parts = auth.split(' ');
    if (parts.length < 2 || parts.first.toLowerCase() != 'bearer') return null;
    final token = parts.sublist(1).join(' ').trim();
    return token.isEmpty ? null : token;
  }

  static bool _isExpiredSessionDetail(Object? detail) {
    if (detail is! String) return false;
    final lower = detail.toLowerCase();
    return lower == 'invalid or expired token' || lower == 'not authenticated';
  }

  /// Handle network errors
  Exception handleNetworkError(dynamic e) {
    if (e is http.ClientException) {
      return Exception(
        'Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}',
      );
    }
    if (e.toString().contains('SocketException') ||
        e.toString().contains('Connection refused')) {
      return Exception(
        'Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.',
      );
    }
    return Exception('Network error: $e');
  }
}
