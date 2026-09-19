/// In-memory GeoJSON FeatureCollection keyed by feature id.
class RideGeoJsonCache {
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
      _byId[id] = feature;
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
