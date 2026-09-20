import 'dart:math' as math;

/// In-memory GeoJSON FeatureCollection keyed by feature id.
class RideGeoJsonCache {
  /// Multiplier that undoes globe/Mercator compression at the ride's latitude.
  static const widthScaleProperty = 'widthScale';

  final Map<String, Map<String, dynamic>> _byId = {};
  DateTime? latestCreatedAt;

  bool get isEmpty => _byId.isEmpty;

  int get length => _byId.length;

  Iterable<Map<String, dynamic>> get features => _byId.values;

  Map<String, dynamic>? featureById(String id) => _byId[id];

  void clear() {
    _byId.clear();
    latestCreatedAt = null;
  }

  void replace(Iterable<dynamic> features) {
    _byId.clear();
    latestCreatedAt = null;
    merge(features);
  }

  void merge(Iterable<dynamic> features) {
    for (final raw in features) {
      if (raw is! Map) continue;
      final feature = Map<String, dynamic>.from(raw);
      final id = _featureId(feature);
      if (id == null) continue;
      _byId[id] = _withWidthScale(feature);
      final created = createdAtOf(feature);
      if (created != null &&
          (latestCreatedAt == null || created.isAfter(latestCreatedAt!))) {
        latestCreatedAt = created;
      }
    }
  }

  Map<String, dynamic> toGeoJson() {
    return {
      'type': 'FeatureCollection',
      'features': _byId.values.toList(growable: false),
    };
  }

  static Map<String, dynamic> _withWidthScale(Map<String, dynamic> feature) {
    final props = feature['properties'];
    final copied = props is Map
        ? Map<String, dynamic>.from(props)
        : <String, dynamic>{};
    final lat = latitudeOf(feature) ?? 0;
    copied[widthScaleProperty] = widthScaleForLatitude(lat);
    feature['properties'] = copied;
    return feature;
  }

  /// Screen-pixel scale that keeps globe strokes as thick as at the equator.
  static double widthScaleForLatitude(double latitude) {
    final clamped = latitude.clamp(-80.0, 80.0);
    return 1.0 / math.cos(clamped * math.pi / 180.0);
  }

  static double? latitudeOf(Map<String, dynamic> feature) {
    final geometry = feature['geometry'];
    if (geometry is! Map) return null;
    final coords = geometry['coordinates'];
    if (coords is! List || coords.isEmpty) return null;
    final sample = _sampleCoordinate(coords);
    if (sample == null || sample.length < 2) return null;
    final lat = sample[1];
    return lat is num ? lat.toDouble() : null;
  }

  static List<dynamic>? _sampleCoordinate(List<dynamic> coords) {
    final mid = coords[coords.length ~/ 2];
    if (mid is! List || mid.isEmpty) return null;
    if (mid.first is num) return mid;
    if (mid.first is List) return _sampleCoordinate(mid);
    return null;
  }

  static String? _featureId(Map<String, dynamic> feature) {
    final id = feature['id'];
    if (id != null && '$id'.isNotEmpty && '$id' != 'null') return '$id';
    final props = feature['properties'];
    if (props is Map && props['id'] != null) return '${props['id']}';
    return null;
  }

  static DateTime? createdAtOf(Map<String, dynamic> feature) {
    final props = feature['properties'];
    if (props is! Map) return null;
    final raw = props['created_at'];
    if (raw == null) return null;
    return DateTime.tryParse('$raw')?.toUtc();
  }
}
