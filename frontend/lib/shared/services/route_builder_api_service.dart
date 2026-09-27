import 'dart:convert';

import 'package:http/http.dart' as http;

import 'base_api_service.dart';

class ElevationSample {
  const ElevationSample({
    required this.distanceM,
    required this.elevationM,
    this.surface,
  });

  final double distanceM;
  final double elevationM;
  final String? surface;
}

class SensorSample {
  const SensorSample({required this.distanceM, required this.value});

  final double distanceM;
  final double value;
}

class SurfaceShare {
  const SurfaceShare({
    required this.surface,
    required this.distanceM,
    required this.fraction,
  });

  final String surface;
  final double distanceM;
  final double fraction;
}

class TrackDetail {
  const TrackDetail({
    required this.id,
    required this.kind,
    required this.name,
    this.distanceM,
    this.durationS,
    this.elapsedS,
    this.elevationM,
    this.elevationLossM,
    this.coordinates = const [],
    this.waypoints = const [],
    this.elevationProfile = const [],
    this.hrProfile = const [],
    this.powerProfile = const [],
    this.speedProfile = const [],
    this.surfaceMix = const [],
    this.surfacePref,
    this.directnessPref,
    this.elevationPref,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
  });

  final String id;
  final String kind;
  final String name;
  final double? distanceM;
  final int? durationS;
  final int? elapsedS;
  final double? elevationM;
  final double? elevationLossM;
  final List<List<double>> coordinates;
  final List<List<double>> waypoints;
  final List<ElevationSample> elevationProfile;
  final List<SensorSample> hrProfile;
  final List<SensorSample> powerProfile;
  final List<SensorSample> speedProfile;
  final List<SurfaceShare> surfaceMix;
  final double? surfacePref;
  final double? directnessPref;
  final double? elevationPref;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;

  bool get isRoute => kind == 'route';

  factory TrackDetail.fromJson(
    Map<String, dynamic> json, {
    bool isRoute = false,
  }) {
    final prefs = json['builder_prefs'];
    return TrackDetail(
      id: '${json['id']}',
      kind: '${json['kind'] ?? (isRoute ? 'route' : 'ride')}',
      name: '${json['name'] ?? ''}',
      distanceM: _asOptionalDouble(json['distance_m']),
      durationS: json['duration_s'] == null ? null : _asInt(json['duration_s']),
      elapsedS: json['elapsed_s'] == null ? null : _asInt(json['elapsed_s']),
      elevationM: _asOptionalDouble(json['elevation_m']),
      elevationLossM: _asOptionalDouble(json['elevation_loss_m']),
      coordinates: _asLngLats(json['coordinates']),
      waypoints: _asLngLats(json['waypoints']),
      elevationProfile: _asProfile(json['elevation_profile']),
      hrProfile: _asSensorProfile(json['hr_profile'], 'bpm'),
      powerProfile: _asSensorProfile(json['power_profile'], 'w'),
      speedProfile: _asSensorProfile(json['speed_profile'], 'kmh'),
      surfaceMix: _asMix(json['surface_mix']),
      surfacePref: prefs is Map ? _asOptionalDouble(prefs['surface']) : null,
      directnessPref: prefs is Map
          ? _asOptionalDouble(prefs['directness'])
          : null,
      elevationPref: prefs is Map
          ? _asOptionalDouble(prefs['elevation'])
          : null,
      minLat: _asOptionalDouble(json['min_lat']),
      maxLat: _asOptionalDouble(json['max_lat']),
      minLng: _asOptionalDouble(json['min_lng']),
      maxLng: _asOptionalDouble(json['max_lng']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kind': kind,
      'name': name,
      'distance_m': distanceM,
      'duration_s': durationS,
      'elapsed_s': elapsedS,
      'elevation_m': elevationM,
      'elevation_loss_m': elevationLossM,
      'coordinates': coordinates,
      'waypoints': waypoints,
      'elevation_profile': [
        for (final sample in elevationProfile)
          {
            'd_m': sample.distanceM,
            'ele_m': sample.elevationM,
            if (sample.surface != null) 'surface': sample.surface,
          },
      ],
      'hr_profile': [
        for (final sample in hrProfile)
          {'d_m': sample.distanceM, 'bpm': sample.value},
      ],
      'power_profile': [
        for (final sample in powerProfile)
          {'d_m': sample.distanceM, 'w': sample.value},
      ],
      'speed_profile': [
        for (final sample in speedProfile)
          {'d_m': sample.distanceM, 'kmh': sample.value},
      ],
      'surface_mix': [
        for (final share in surfaceMix)
          {
            'surface': share.surface,
            'distance_m': share.distanceM,
            'fraction': share.fraction,
          },
      ],
      'builder_prefs': {
        'surface': surfacePref,
        'directness': directnessPref,
        'elevation': elevationPref,
      },
      'min_lat': minLat,
      'max_lat': maxLat,
      'min_lng': minLng,
      'max_lng': maxLng,
    };
  }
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
    this.surfaceMix = const [],
  });

  final List<List<double>> coordinates;
  final double distanceM;
  final double elevationM;
  final double elevationLossM;
  final int durationS;
  final List<double>? elevations;
  final List<ElevationSample> elevationProfile;
  final List<SurfaceShare> surfaceMix;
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
        surfaceMix: _asMix(data['surface_mix']),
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
    List<List<double>>? waypoints,
    Map<String, double?>? builderPrefs,
    List<ElevationSample>? elevationProfile,
    List<SurfaceShare>? surfaceMix,
    String? routeId,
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
        if (waypoints != null) 'waypoints': waypoints,
        if (builderPrefs != null) 'builder_prefs': builderPrefs,
        if (elevationProfile != null)
          'elevation_profile': [
            for (final sample in elevationProfile)
              {
                'd_m': sample.distanceM,
                'ele_m': sample.elevationM,
                if (sample.surface != null) 'surface': sample.surface,
              },
          ],
        if (surfaceMix != null)
          'surface_mix': [
            for (final share in surfaceMix)
              {
                'surface': share.surface,
                'distance_m': share.distanceM,
                'fraction': share.fraction,
              },
          ],
      };
      final updating = routeId != null && routeId.isNotEmpty;
      final response = updating
          ? await http.put(
              Uri.parse('${BaseApiService.baseUrl}/routes/$routeId/track'),
              headers: BaseApiService.jsonHeaders(),
              body: jsonEncode(body),
            )
          : await http.post(
              Uri.parse('${BaseApiService.baseUrl}/routes/save'),
              headers: BaseApiService.jsonHeaders(),
              body: jsonEncode(body),
            );
      final ok = updating
          ? response.statusCode == 200
          : response.statusCode == 201;
      if (!ok) {
        throw handleError(response, updating ? 'update route' : 'save route');
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }

  Future<TrackDetail> fetchDetail({
    required String id,
    required bool isRoute,
  }) async {
    try {
      final path = isRoute ? '/routes/$id/detail' : '/activities/$id/detail';
      final response = await http.get(
        Uri.parse('${BaseApiService.baseUrl}$path'),
        headers: BaseApiService.jsonHeaders(),
      );
      if (response.statusCode != 200) {
        throw handleError(response, 'load track');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return TrackDetail.fromJson(data, isRoute: isRoute);
    } catch (e) {
      if (e is Exception) rethrow;
      throw handleNetworkError(e);
    }
  }
}

List<List<double>> _asLngLats(dynamic raw) {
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

List<double>? _asDoubles(dynamic raw) {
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

List<SensorSample> _asSensorProfile(dynamic raw, String valueKey) {
  if (raw is! List) return const [];
  final out = <SensorSample>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final distance = item['d_m'];
    final value = item[valueKey];
    if (distance is num && value is num) {
      out.add(
        SensorSample(distanceM: distance.toDouble(), value: value.toDouble()),
      );
    }
  }
  return out;
}

List<ElevationSample> _asProfile(dynamic raw) {
  if (raw is! List) return const [];
  final out = <ElevationSample>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final distance = item['d_m'];
    final elevation = item['ele_m'];
    if (distance is num && elevation is num) {
      final surface = item['surface'];
      out.add(
        ElevationSample(
          distanceM: distance.toDouble(),
          elevationM: elevation.toDouble(),
          surface: surface is String && surface.isNotEmpty ? surface : null,
        ),
      );
    }
  }
  return out;
}

List<SurfaceShare> _asMix(dynamic raw) {
  if (raw is! List) return const [];
  final out = <SurfaceShare>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final surface = item['surface'];
    if (surface is! String || surface.isEmpty) continue;
    out.add(
      SurfaceShare(
        surface: surface,
        distanceM: _asDouble(item['distance_m']),
        fraction: _asDouble(item['fraction']),
      ),
    );
  }
  return out;
}

double? _asOptionalDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse('$value') ?? 0;
}
