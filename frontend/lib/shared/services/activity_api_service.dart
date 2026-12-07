import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'base_api_service.dart';

class ActivityApiService extends BaseApiService {
  Future<Map<String, dynamic>> getStats({
    bool charts = false,
    bool exploration = false,
    bool highlights = false,
  }) async {
    try {
      final params = <String, String>{
        if (charts) 'charts': 'true',
        if (exploration) 'exploration': 'true',
        if (highlights) 'highlights': 'true',
      };
      final response = await BaseApiService.api.send(
        'GET',
        '${BaseApiService.baseUrl}/activities/stats',
        query: params.isEmpty ? null : params,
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
      final response = await BaseApiService.api.send('GET', '${BaseApiService.baseUrl}/integrations');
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
      final response = await BaseApiService.api.send('GET', '${BaseApiService.baseUrl}/activities/sync');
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
      final response = await BaseApiService.api.send('GET', '${BaseApiService.baseUrl}/integrations/$provider/authorize');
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

  Future<Map<String, dynamic>> refreshIntegrations() async {
    try {
      final response = await BaseApiService.api.send('POST', '${BaseApiService.baseUrl}/integrations/refresh');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'refresh integrations');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> startSync(
    String provider, {
    String mode = 'delta',
  }) async {
    try {
      final response = await BaseApiService.api.send('POST', '${BaseApiService.baseUrl}/integrations/$provider/sync?mode=$mode',);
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
      final response = await BaseApiService.api.send('POST', '${BaseApiService.baseUrl}/integrations/$provider/cancel');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'cancel $provider sync');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> connectAppleHealth() async {
    try {
      final response = await BaseApiService.api.send('POST', '${BaseApiService.baseUrl}/integrations/apple_health');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'connect Apple Health');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> ingestActivities(
    List<Map<String, dynamic>> activities, {
    String provider = 'apple_health',
  }) async {
    try {
      final response = await BaseApiService.api.send('POST', '${BaseApiService.baseUrl}/activities/ingest?provider=$provider', body: jsonEncode({'activities': activities}));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'import Apple Health rides');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<void> disconnect(String provider) async {
    try {
      final response = await BaseApiService.api.send('DELETE', '${BaseApiService.baseUrl}/integrations/$provider');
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
      final response = await BaseApiService.api.send('DELETE', '${BaseApiService.baseUrl}/activities?provider=$provider');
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
    DateTime? after,
    Map<String, dynamic>? filters,
  }) async {
    try {
      final params = <String, dynamic>{
        if (after != null) 'after': after.toUtc().toIso8601String(),
        ...?filters,
      };
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/activities/map',
      ).replace(queryParameters: params.isEmpty ? null : params);
      final response = await BaseApiService.api.send('GET', '$uri');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load rides');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> activityFacets() async {
    try {
      final response = await BaseApiService.api.send('GET', '${BaseApiService.baseUrl}/activities/facets');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw handleError(response, 'load ride filters');
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> listActivities({
    int limit = 30,
    String? cursor,
    Map<String, dynamic>? filters,
  }) async {
    try {
      final params = <String, dynamic>{
        'limit': '$limit',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        ...?filters,
      };
      final uri = Uri.parse(
        '${BaseApiService.baseUrl}/activities',
      ).replace(queryParameters: params);
      final response = await BaseApiService.api.send('GET', '$uri');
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
