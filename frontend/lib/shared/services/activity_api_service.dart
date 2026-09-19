import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'base_api_service.dart';

class ActivityApiService extends BaseApiService {
  Future<Map<String, dynamic>> getStats() async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/activities/stats'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load ride stats');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getIntegrations() async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/integrations'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load integrations');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> getSyncStatus() async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/activities/sync'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load sync status');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<String?> authorizeUrl(String provider) async {
    try {
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}/integrations/$provider/authorize'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (body['configured'] == false) return null;
        return body['url'] as String?;
      }
      throw handleError(response, 'start $provider connect');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> startSync(String provider) async {
    try {
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/integrations/$provider/sync'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'start $provider sync');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> cancelSync(String provider) async {
    try {
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/integrations/$provider/cancel'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'cancel $provider sync');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> disconnect(String provider) async {
    try {
      final response = await http.delete(
        Uri.parse('${BaseApiService.baseUrl}/integrations/$provider'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) return;
      throw handleError(response, 'disconnect $provider');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> uploadGpx(
    File file, {
    String provider = 'upload',
  }) async {
    try {
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/activities/upload?provider=$provider',
      );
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
      throw handleError(response, 'upload GPX');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<int> deleteActivities({required String provider}) async {
    try {
      final response = await http.delete(
        Uri.parse('${BaseApiService.baseUrl}/activities?provider=$provider'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        return (body['deleted'] as num?)?.toInt() ?? 0;
      }
      throw handleError(response, 'delete rides');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> mapGeoJson({
    required double west,
    required double south,
    required double east,
    required double north,
    required double zoom,
  }) async {
    try {
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/activities/map'
        '?west=$west&south=$south&east=$east&north=$north&zoom=$zoom',
      );
      final response = await http.get(
        uri,
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load rides');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}
