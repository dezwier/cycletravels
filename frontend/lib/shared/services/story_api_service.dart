import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class StoryApiService extends BaseApiService {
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
      final url = '${BaseApiService.baseUrl}/stories?profile_id=$profileId';
      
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
        throw handleError(response, 'create story');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getAllStories() async {
    try {
      final url = '${BaseApiService.baseUrl}/stories';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getStory(String storyId) async {
    try {
      final url = '${BaseApiService.baseUrl}/stories/$storyId';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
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
      final url = '${BaseApiService.baseUrl}/stories/$storyId';
      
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
        throw handleError(response, 'update story');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> deleteStory(String storyId) async {
    try {
      final url = '${BaseApiService.baseUrl}/stories/$storyId';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

