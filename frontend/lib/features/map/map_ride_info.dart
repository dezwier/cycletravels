import 'package:intl/intl.dart';

/// Ride metadata carried on map GeoJSON features.
class MapRideInfo {
  const MapRideInfo({
    required this.id,
    this.name,
    this.provider,
    this.sportType,
    this.startedAt,
    this.distanceM,
    this.durationS,
    this.elapsedS,
    this.elevationM,
    this.storyId,
    this.storyTitle,
    this.mediaKind,
    this.mediaUrl,
  });

  final String id;
  final String? name;
  final String? provider;
  final String? sportType;
  final DateTime? startedAt;
  final double? distanceM;
  final int? durationS;
  final int? elapsedS;
  final double? elevationM;
  final String? storyId;
  final String? storyTitle;
  final String? mediaKind;
  final String? mediaUrl;

  factory MapRideInfo.fromProperties(Map<String, Object?> properties) {
    return MapRideInfo(
      id: _asString(properties['id']) ?? '',
      name: _asString(properties['name']),
      provider: _asString(properties['provider']),
      sportType: _asString(properties['sport_type']),
      startedAt: _asDate(properties['started_at']),
      distanceM: _asDouble(properties['distance_m']),
      durationS: _asInt(properties['duration_s']),
      elapsedS: _asInt(properties['elapsed_s']),
      elevationM: _asDouble(properties['elevation_m']),
      storyId: _asString(properties['story_id']),
      storyTitle: _asString(properties['story_title']),
      mediaKind:
          _asString(properties['media_kind']) ??
          _mediaField(properties['media'], 'kind'),
      mediaUrl:
          _asString(properties['media_url']) ??
          _mediaField(properties['media'], 'url'),
    );
  }

  String get title {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return 'Ride';
  }

  bool get hasCollection {
    final id = storyId?.trim() ?? '';
    final label = storyTitle?.trim() ?? '';
    return id.isNotEmpty && label.isNotEmpty;
  }

  String? get dateLabel {
    final date = startedAt;
    if (date == null) return null;
    return DateFormat('d MMM y').format(date.toLocal());
  }

  String? get dateTimeLabel {
    final date = startedAt;
    if (date == null) return null;
    return DateFormat('d MMM y · HH:mm').format(date.toLocal());
  }

  String? get distanceLabel {
    final meters = distanceM;
    if (meters == null || meters <= 0) return null;
    final km = meters / 1000;
    if (km >= 10) return '${km.round()} km';
    return '${km.toStringAsFixed(1)} km';
  }

  String? get durationLabel {
    final seconds = durationS;
    if (seconds == null || seconds <= 0) return null;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h';
    return '${minutes}m';
  }

  String? get elevationLabel {
    final meters = elevationM;
    if (meters == null || meters <= 0) return null;
    return '${meters.round()} m';
  }

  String? get sportLabel {
    final raw = sportType?.trim() ?? '';
    if (raw.isEmpty) return null;
    final key = raw.replaceAll(RegExp(r'[\s_]'), '').toLowerCase();
    const aliases = {
      'mountainbikeride': 'Mtb',
      'emountainbikeride': 'E-Mtb',
      'mtb': 'Mtb',
    };
    final alias = aliases[key];
    if (alias != null) return alias;
    return raw
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll('_', ' ');
  }

  List<String> get metaChips {
    return [
      if (dateLabel != null) dateLabel!,
      if (sportLabel != null) sportLabel!,
    ];
  }

  List<String> get statChips {
    return [
      if (distanceLabel != null) distanceLabel!,
      if (durationLabel != null) durationLabel!,
      if (elevationLabel != null) elevationLabel!,
    ];
  }

  static String? _mediaField(Object? raw, String key) {
    if (raw is! Map) return null;
    return _asString(raw[key]);
  }

  static String? _asString(Object? value) {
    if (value == null) return null;
    final text = '$value'.trim();
    return text.isEmpty || text == 'null' ? null : text;
  }

  static DateTime? _asDate(Object? value) {
    final text = _asString(value);
    if (text == null) return null;
    return DateTime.tryParse(text);
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(_asString(value) ?? '');
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(_asString(value) ?? '');
  }
}
