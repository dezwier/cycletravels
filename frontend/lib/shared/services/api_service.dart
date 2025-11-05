import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config/app_config.dart';

class ApiService {
  static String get baseUrl {
    // Use the configured base URL from AppConfig
    // This will automatically use Railway URL if useRailway is true
    return AppConfig.baseUrl;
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> getProfile(String profileId) async {
    try {
      final url = '$baseUrl/profiles/$profileId';
      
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
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> createGuide({
    required String title,
    String? summary,
    String? text,
    String? imageUrl,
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
          'image_url': imageUrl,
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> updateGuide({
    required String guideId,
    String? title,
    String? summary,
    String? text,
    String? imageUrl,
  }) async {
    try {
      final url = '$baseUrl/guides/$guideId';
      
      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (summary != null) body['summary'] = summary;
      if (text != null) body['text'] = text;
      if (imageUrl != null) body['image_url'] = imageUrl;
      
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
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
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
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
      final url = '$baseUrl/profiles/$profileId';
      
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
        try {
          final error = jsonDecode(response.body);
          final errorDetail = error['detail'];
          if (errorDetail is String) {
            throw Exception(errorDetail);
          } else if (errorDetail is List && errorDetail.isNotEmpty) {
            final firstError = errorDetail[0];
            throw Exception(firstError['msg'] ?? 'Validation error');
          }
          throw Exception('Failed to update profile');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to update profile. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getAllRoutes() async {
    try {
      final url = '$baseUrl/routes';
      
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
          throw Exception(error['detail'] ?? 'Failed to fetch routes');
        } catch (_) {
          throw Exception('Failed to fetch routes. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  // Story methods
  Future<Map<String, dynamic>> createStory({
    required String title,
    String? summary,
    String? text,
    required double latitude,
    required double longitude,
    String? imageUrl,
    required String profileId,
    String? routeId,
  }) async {
    try {
      final url = '$baseUrl/stories?profile_id=$profileId';
      
      final Map<String, dynamic> body = {
        'title': title,
        'latitude': latitude,
        'longitude': longitude,
      };
      if (summary != null) body['summary'] = summary;
      if (text != null) body['text'] = text;
      if (imageUrl != null) body['image_url'] = imageUrl;
      if (routeId != null) body['route_id'] = routeId;
      
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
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
          throw Exception('Failed to create story');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to create story. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getAllStories() async {
    try {
      final url = '$baseUrl/stories';
      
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
          throw Exception(error['detail'] ?? 'Failed to fetch stories');
        } catch (_) {
          throw Exception('Failed to fetch stories. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> getStory(String storyId) async {
    try {
      final url = '$baseUrl/stories/$storyId';
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch story');
        } catch (_) {
          throw Exception('Failed to fetch story. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<Map<String, dynamic>> updateStory({
    required String storyId,
    String? title,
    String? summary,
    String? text,
    double? latitude,
    double? longitude,
    String? imageUrl,
    String? routeId,
  }) async {
    try {
      final url = '$baseUrl/stories/$storyId';
      
      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (summary != null) body['summary'] = summary;
      if (text != null) body['text'] = text;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;
      // Always include image_url if provided (send empty string to clear, null to keep unchanged)
      if (imageUrl != null) {
        body['image_url'] = imageUrl.trim().isEmpty ? null : imageUrl.trim();
      }
      if (routeId != null) body['route_id'] = routeId;
      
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
          throw Exception('Failed to update story');
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to update story. Status: ${response.statusCode}. Response: ${response.body}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }

  Future<void> deleteStory(String storyId) async {
    try {
      final url = '$baseUrl/stories/$storyId';
      
      final response = await http.delete(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );
      
      if (response.statusCode != 204) {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to delete story');
        } catch (_) {
          throw Exception('Failed to delete story. Status: ${response.statusCode}');
        }
      }
    } on http.ClientException catch (e) {
      throw Exception('Connection error: Unable to reach the server at ${AppConfig.baseUrl}. Make sure the backend is running. Error: ${e.message}');
    } catch (e) {
      if (e.toString().contains('SocketException') || 
          e.toString().contains('Connection refused')) {
        throw Exception('Connection refused: The backend server at ${AppConfig.baseUrl} is not reachable. Please ensure the backend is running.');
      }
      throw Exception('Network error: $e');
    }
  }
}

