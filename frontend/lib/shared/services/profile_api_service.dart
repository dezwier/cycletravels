import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class ProfileApiService extends BaseApiService {
  /// `POST /auth/firebase`: a Firebase ID token for an app session.
  ///
  /// Returns the profile with `access_token`. A 409 means the email already
  /// belongs to another account.
  Future<Map<String, dynamic>> signInWithFirebase(String idToken) async {
    try {
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/auth/firebase'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'id_token': idToken}),
      );
      if (response.statusCode == 200) {
        return _unwrapAuth(jsonDecode(response.body) as Map<String, dynamic>);
      }
      if (response.statusCode == 409) throw const EmailInUseException();
      if (response.statusCode == 401) throw const SignInRefusedException();
      throw handleError(response, 'sign in');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  /// `DELETE /account/data`: rides, photos, stories, routes, guides, messages.
  Future<void> deleteAccountData() =>
      _delete('/account/data', 'delete your data');

  /// `DELETE /account`: everything, including the Firebase user.
  Future<void> deleteAccount() => _delete('/account', 'delete your account');

  Future<void> _delete(String path, String operation) async {
    try {
      final response = await http.delete(
        Uri.parse('${BaseApiService.baseUrl}$path'),
        headers: BaseApiService.authHeaders(),
      );
      if (response.statusCode != 204) throw handleError(response, operation);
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
        headers: BaseApiService.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch profile');
        } catch (_) {
          throw Exception(
            'Failed to fetch profile. Status: ${response.statusCode}',
          );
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
    String? bio,
    String? imageUrl,
    String? location,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/profiles/$profileId';

      final Map<String, dynamic> body = {};
      if (user != null) body['user'] = user;
      if (fullName != null) body['full_name'] = fullName;
      if (bio != null) body['bio'] = bio;
      if (imageUrl != null) body['image_url'] = imageUrl;
      if (location != null) body['location'] = location;

      final response = await http.put(
        Uri.parse(url),
        headers: BaseApiService.jsonHeaders(),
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

/// The backend refused the sign-in: this email belongs to another account.
class EmailInUseException implements Exception {
  const EmailInUseException();
}

/// `POST /auth/firebase` answered 401: the token was not accepted.
class SignInRefusedException implements Exception {
  const SignInRefusedException();
}
