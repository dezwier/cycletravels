import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config/app_config.dart';
import 'auth_service.dart';

/// Base class for API services with common functionality
abstract class BaseApiService {
  static String get baseUrl {
    // Use the configured base URL from AppConfig
    // This will automatically use Railway URL if useRailway is true
    return AppConfig.baseUrl;
  }

  static Map<String, String> jsonHeaders() {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = AuthService.accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Map<String, String> authHeaders() {
    final headers = <String, String>{};
    final token = AuthService.accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Handle common HTTP errors and throw appropriate exceptions
  Exception handleError(http.Response response, String operation) {
    if (response.statusCode == 429) {
      return Exception(
        'Strava asked us to wait (429 Too Many Requests). '
        'The 15-minute limit resets at :00, :15, :30 and :45; the daily limit resets at midnight UTC. '
        'Already imported rides are kept — wait for the next window, then tap Resume.',
      );
    }
    try {
      final error = jsonDecode(response.body);
      final errorDetail = error['detail'];
      if (errorDetail is String) {
        return Exception(errorDetail);
      } else if (errorDetail is List && errorDetail.isNotEmpty) {
        final firstError = errorDetail[0];
        return Exception(firstError['msg'] ?? 'Validation error');
      }
      return Exception('Failed to $operation');
    } catch (e) {
      if (e is Exception) return e;
      return Exception('Failed to $operation. Status: ${response.statusCode}. Response: ${response.body}');
    }
  }

  /// Handle network errors
  Exception handleNetworkError(dynamic e) {
    if (e is http.ClientException) {
      return Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    }
    if (e.toString().contains('SocketException') || 
        e.toString().contains('Connection refused')) {
      return Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
    }
    return Exception('Network error: $e');
  }
}
