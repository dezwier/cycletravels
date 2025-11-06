import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class GuideApiService extends BaseApiService {
  Future<Map<String, dynamic>> createGuide({
    required String title,
    String? summary,
    String? text,
    String? imageUrl,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/guides?profile_id=$profileId';
      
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
        throw handleError(response, 'create guide');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getAllGuides() async {
    try {
      final url = '${BaseApiService.baseUrl}/guides';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getGuide(String guideId) async {
    try {
      final url = '${BaseApiService.baseUrl}/guides/$guideId';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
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
      final url = '${BaseApiService.baseUrl}/guides/$guideId';
      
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
        throw handleError(response, 'update guide');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> deleteGuide(String guideId) async {
    try {
      final url = '${BaseApiService.baseUrl}/guides/$guideId';
      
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
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

