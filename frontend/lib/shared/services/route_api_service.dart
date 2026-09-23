import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'base_api_service.dart';

class RouteApiService extends BaseApiService {
  Future<Map<String, dynamic>> createRoute({
    required String title,
    String? subtitle,
    String? summary,
    String? intro,
    String? text,
    String? country,
    double? length,
    double? elevation,
    String? difficulty,
    String? imageUrl,
    String? gpxUrl,
    double? latitude,
    double? longitude,
    String? category,
    required String profileId,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/routes?profile_id=$profileId';

      final Map<String, dynamic> body = {'title': title};
      if (subtitle != null) body['subtitle'] = subtitle;
      if (summary != null) body['summary'] = summary;
      if (intro != null) body['intro'] = intro;
      if (text != null) body['text'] = text;
      if (country != null) body['country'] = country;
      if (length != null) body['length'] = length;
      if (elevation != null) body['elevation'] = elevation;
      if (difficulty != null) body['difficulty'] = difficulty;
      if (imageUrl != null) body['image_url'] = imageUrl;
      if (gpxUrl != null) body['gpx_url'] = gpxUrl;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;
      if (category != null) body['category'] = category;

      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'create route');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> uploadGpx(File file) async {
    try {
      final uri = Uri.parse('${BaseApiService.baseUrl}/routes/upload');
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(BaseApiService.authHeaders());
      final filename = file.path.split(RegExp(r'[\\/]')).last;
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: filename,
        ),
      );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'upload GPX route');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<List<Map<String, dynamic>>> getAllRoutes() async {
    try {
      final url = '${BaseApiService.baseUrl}/routes';

      final response = await http.get(
        Uri.parse(url),
        headers: BaseApiService.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => item as Map<String, dynamic>).toList();
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch routes');
        } catch (_) {
          throw Exception(
            'Failed to fetch routes. Status: ${response.statusCode}',
          );
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getRoute(String routeId) async {
    try {
      final url = '${BaseApiService.baseUrl}/routes/$routeId';

      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to fetch route');
        } catch (_) {
          throw Exception(
            'Failed to fetch route. Status: ${response.statusCode}',
          );
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> updateRoute({
    required String routeId,
    String? title,
    String? subtitle,
    String? summary,
    String? intro,
    String? text,
    String? country,
    double? length,
    double? elevation,
    String? difficulty,
    String? imageUrl,
    String? gpxUrl,
    double? latitude,
    double? longitude,
    String? category,
  }) async {
    try {
      final url = '${BaseApiService.baseUrl}/routes/$routeId';

      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (subtitle != null) body['subtitle'] = subtitle;
      if (summary != null) body['summary'] = summary;
      if (intro != null) body['intro'] = intro;
      if (text != null) body['text'] = text;
      if (country != null) body['country'] = country;
      if (length != null) body['length'] = length;
      if (elevation != null) body['elevation'] = elevation;
      if (difficulty != null) body['difficulty'] = difficulty;
      if (imageUrl != null) body['image_url'] = imageUrl;
      if (gpxUrl != null) body['gpx_url'] = gpxUrl;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;
      if (category != null) body['category'] = category;

      final response = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw handleError(response, 'update route');
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> deleteRoute(String routeId) async {
    try {
      final url = '${BaseApiService.baseUrl}/routes/$routeId';

      final response = await http.delete(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode != 204) {
        try {
          final error = jsonDecode(response.body);
          throw Exception(error['detail'] ?? 'Failed to delete route');
        } catch (_) {
          throw Exception(
            'Failed to delete route. Status: ${response.statusCode}',
          );
        }
      }
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}
