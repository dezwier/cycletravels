import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class ProfileApiService extends BaseApiService {
  Future<Map<String, dynamic>> createProfile({
    required String email,
    required String password,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/profiles';
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );
      
      if (response.statusCode == 201) {
        return _unwrapAuth(jsonDecode(response.body) as Map<String, dynamic>);
      } else {
        throw handleError(response, 'create profile');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final loginUrl = '${BaseApiService.baseUrl}/profiles/login';
      final response = await http.post(
        Uri.parse(loginUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );
      
      if (response.statusCode == 200) {
        return _unwrapAuth(jsonDecode(response.body) as Map<String, dynamic>);
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to login');
        } catch (_) {
          throw Exception('Failed to login. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getProfile(String profileId) async {
    try {
      final url = '${BaseApiService.baseUrl}/profiles/$profileId';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch profile');
        } catch (_) {
          throw Exception('Failed to fetch profile. Status: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> updateProfile({
    required String profileId,
    String? user,
    String? fullName,
    String? email,
    String? bio,
    String? imageUrl,
    String? location,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/profiles/$profileId';
      
      final Map<String, dynamic> body = {};
      if (user != null) body['user'] = user;
      if (fullName != null) body['full_name'] = fullName;
      if (email != null) body['email'] = email;
      if (bio != null) body['bio'] = bio;
      if (imageUrl != null) body['image_url'] = imageUrl;
      if (location != null) body['location'] = location;
      
      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'update profile');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

Map<String, dynamic> _unwrapAuth(Map<String, dynamic> body) {
  final token = body['access_token'];
  final profile = body['profile'];
  if (profile is Map<String, dynamic>) {
    return {
      ...profile,
      if (token != null) 'access_token': token,
      if (body['token_type'] != null) 'token_type': body['token_type'],
    };
  }
  return body;
}

