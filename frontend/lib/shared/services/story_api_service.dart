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
    String? routeColor,
    String kind = 'travel',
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
      if (routeColor != null) body['route_color'] = routeColor;
      body['kind'] = kind;

      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'create travel');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> listStories({
    int limit = 20,
    String? cursor,
    String? profileId,
    String kind = 'travel',
  }) async {
    try {
      final params = <String, String>{
        'limit': '$limit',
        'kind': kind,
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        if (profileId != null && profileId.isNotEmpty) 'profile_id': profileId,
      };
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/stories',
      ).replace(queryParameters: params);
      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'fetch travels');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getAllStories({
    String? profileId,
    String kind = 'travel',
  }) async {
    final all = <Map<String, dynamic>>[];
    String? cursor;
    do {
      final page = await listStories(
        limit: 50,
        cursor: cursor,
        profileId: profileId,
        kind: kind,
      );
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      all.addAll(items);
      cursor = page['next_cursor'] as String?;
    } while (cursor != null && cursor.isNotEmpty);
    return all;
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
          throw Exception(error['detail'] ?? 'Failed to fetch travel');
        } catch (_) {
          throw Exception(
            'Failed to fetch travel. Status: ${response.statusCode}',
          );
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
    String? routeColor,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/stories/$storyId';

      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (summary != null) body['summary'] = summary;
      if (text != null) body['text'] = text;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;
      if (imageUrl != null) {
        body['image_url'] = imageUrl.trim().isEmpty ? null : imageUrl.trim();
      }
      if (routeId != null) body['route_id'] = routeId;
      if (routeColor != null) body['route_color'] = routeColor;

      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'update travel');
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
          throw Exception(error['detail'] ?? 'Failed to delete travel');
        } catch (_) {
          throw Exception(
            'Failed to delete travel. Status: ${response.statusCode}',
          );
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> reorderStories(List<String> ids) async {
    try {
      final response = await http.put(
        Uri.parse('${BaseApiService.baseUrl}/stories/order'),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode({'ids': ids}),
      );
      if (response.statusCode != 204) {
        throw handleError(response, 'save travel order');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> assignActivities({
    required String storyId,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/stories/$storyId/activities'),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode(payload),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'add rides to travel');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> assignRoutes({
    required String storyId,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/stories/$storyId/routes'),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode(payload),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'add routes to planned travel');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> listStoryActivities({
    required String storyId,
    int limit = 30,
    String? cursor,
  }) async {
    try {
      final params = <String, String>{
        'limit': '$limit',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      };
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/stories/$storyId/activities',
      ).replace(queryParameters: params);
      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load travel rides');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> storyStats(String storyId) async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/stories/$storyId/stats'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load travel stats');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> storyMapGeoJson(String storyId) async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/stories/$storyId/map'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load travel map');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}
