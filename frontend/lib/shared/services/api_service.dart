import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class ApiService {
  static String get baseUrl {
    // For web, use 127.0.0.1 explicitly to avoid browser DNS resolution issues
    // Some browsers block localhost but allow 127.0.0.1
    if (kIsWeb) {
      // Use 127.0.0.1 for web - more reliable in browser environments
      return 'http://127.0.0.1:8000/api/v1';
    } else {
      // For mobile/desktop, you might want to use 10.0.2.2 for Android emulator
      // or the actual IP address of your development machine
      return 'http://localhost:8000/api/v1';
    }
  }

  Future<Map<String, dynamic>> createProfile({
    required String email,
    required String password,
  }) async {
    try {
      // Debug: Print the URL being used (only in debug mode)
      final url = '$baseUrl/profiles';
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );
      
      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          final errorDetail = error['detail'];
          if (errorDetail is String) {
            throw Exception(errorDetail);
          } else if (errorDetail is List && errorDetail.isNotEmpty) {
            // Handle validation errors
            final firstError = errorDetail[0];
            throw Exception(firstError['msg'] ?? 'Validation error');
          }
          throw Exception('Failed to create profile');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to create profile. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      // Debug: Print the URL being used (only in debug mode)
      final loginUrl = '$baseUrl/profiles/login';
      final response = await http.post(
        Uri.parse(loginUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to login');
        } catch (_) {
          throw Exception('Failed to login. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> createGuide({
    required String title,
    String? summary,
    String? text,
    required String profileId,
  }) async {
    try {
      final url = '$baseUrl/guides?profile_id=$profileId';
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': title,
          'summary': summary,
          'text': text,
        }),
      );
      
      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          final errorDetail = error['detail'];
          if (errorDetail is String) {
            throw Exception(errorDetail);
          } else if (errorDetail is List && errorDetail.isNotEmpty) {
            final firstError = errorDetail[0];
            throw Exception(firstError['msg'] ?? 'Validation error');
          }
          throw Exception('Failed to create guide');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to create guide. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getAllGuides() async {
    try {
      final url = '$baseUrl/guides';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch guides');
        } catch (_) {
          throw Exception('Failed to fetch guides. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> getGuide(String guideId) async {
    try {
      final url = '$baseUrl/guides/$guideId';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch guide');
        } catch (_) {
          throw Exception('Failed to fetch guide. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> updateGuide({
    required String guideId,
    String? title,
    String? summary,
    String? text,
  }) async {
    try {
      final url = '$baseUrl/guides/$guideId';
      
      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (summary != null) body['summary'] = summary;
      if (text != null) body['text'] = text;
      
      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          final errorDetail = error['detail'];
          if (errorDetail is String) {
            throw Exception(errorDetail);
          } else if (errorDetail is List && errorDetail.isNotEmpty) {
            final firstError = errorDetail[0];
            throw Exception(firstError['msg'] ?? 'Validation error');
          }
          throw Exception('Failed to update guide');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to update guide. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<void> deleteGuide(String guideId) async {
    try {
      final url = '$baseUrl/guides/$guideId';
      
      final response = await http.delete(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode != 204) {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to delete guide');
        } catch (_) {
          throw Exception('Failed to delete guide. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at http://localhost:8000. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at http://localhost:8000 is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }
}

