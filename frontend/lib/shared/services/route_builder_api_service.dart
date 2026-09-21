import 'dart:convert';

import 'package:http/http.dart' as http;

import 'base_api_service.dart';

class RoutePreview {
  const RoutePreview({
    required this.coordinates,
    required this.distanceM,
    required this.elevationM,
  });

  final List<List<double>> coordinates;
  final double distanceM;
  final double elevationM;
}

class RouteBuilderApiService extends BaseApiService {
  Future<RoutePreview> preview({
    required List<List<double>> points,
    double? surface,
    double? directness,
    double? elevation,
  }) async {
    try {
      final body = <String, dynamic>{
        'points': points,
        if (surface != null) 'surface': surface,
        if (directness != null) 'directness': directness,
        if (elevation != null) 'elevation': elevation,
      };
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/routes/preview'),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode(body),
      );
      if (response.statusCode != 200) {
        throw handleError(response, 'preview route');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return RoutePreview(
        coordinates: _asLngLats(data['coordinates']),
        distanceM: _asDouble(data['distance_m']),
        elevationM: _asDouble(data['elevation_m']),
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  static List<List<double>> _asLngLats(dynamic raw) {
    if (raw is! List) return const [];
    final out = <List<double>>[];
    for (final item in raw) {
      if (item is! List || item.length < 2) continue;
      final lng = item[0];
      final lat = item[1];
      if (lng is num && lat is num) {
        out.add([lng.toDouble(), lat.toDouble()]);
      }
    }
    return out;
  }

  static double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? 0;
  }
}
