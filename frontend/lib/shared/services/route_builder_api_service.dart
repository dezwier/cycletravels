import 'dart:convert';

import 'package:http/http.dart' as http;

import 'base_api_service.dart';

class ElevationSample {
  const ElevationSample({required this.distanceM, required this.elevationM});

  final double distanceM;
  final double elevationM;
}

class RoutePreview {
  const RoutePreview({
    required this.coordinates,
    required this.distanceM,
    required this.elevationM,
    this.elevationLossM = 0,
    this.durationS = 0,
    this.elevations,
    this.elevationProfile = const [],
  });

  final List<List<double>> coordinates;
  final double distanceM;
  final double elevationM;
  final double elevationLossM;
  final int durationS;
  final List<double>? elevations;
  final List<ElevationSample> elevationProfile;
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
        elevationLossM: _asDouble(data['elevation_loss_m']),
        durationS: _asInt(data['duration_s']),
        elevations: _asDoubles(data['elevations']),
        elevationProfile: _asProfile(data['elevation_profile']),
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<Map<String, dynamic>> save({
    required String title,
    required List<List<double>> coordinates,
    List<double>? elevations,
    required double distanceM,
    int? durationS,
    double? elevationM,
    double? elevationLossM,
  }) async {
    try {
      final body = <String, dynamic>{
        'title': title,
        'coordinates': coordinates,
        'distance_m': distanceM,
        if (elevations != null) 'elevations': elevations,
        if (durationS != null) 'duration_s': durationS,
        if (elevationM != null) 'elevation_m': elevationM,
        if (elevationLossM != null) 'elevation_loss_m': elevationLossM,
      };
      final response = await http.post(
        Uri.parse('${BaseApiService.baseUrl}/routes/save'),
        headers: BaseApiService.jsonHeaders(),
        body: jsonEncode(body),
      );
      if (response.statusCode != 201) {
        throw handleError(response, 'save route');
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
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

  static List<double>? _asDoubles(dynamic raw) {
    if (raw is! List) return null;
    final out = <double>[];
    for (final item in raw) {
      if (item is num) {
        out.add(item.toDouble());
      } else {
        return null;
      }
    }
    return out;
  }

  static List<ElevationSample> _asProfile(dynamic raw) {
    if (raw is! List) return const [];
    final out = <ElevationSample>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final distance = item['d_m'];
      final elevation = item['ele_m'];
      if (distance is num && elevation is num) {
        out.add(
          ElevationSample(
            distanceM: distance.toDouble(),
            elevationM: elevation.toDouble(),
          ),
        );
      }
    }
    return out;
  }

  static double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? 0;
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse('$value') ?? 0;
  }
}
