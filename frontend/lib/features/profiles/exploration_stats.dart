import 'dart:math' as math;

/// All-time countries and 1 km cells derived from ride tracks.
class ExplorationStats {
  const ExplorationStats({this.countryCodes = const [], this.cells = const []});

  final List<String> countryCodes;
  final List<List<int>> cells;

  static const empty = ExplorationStats();

  factory ExplorationStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    final codes = json['country_codes'];
    final cells = json['cells'];
    return ExplorationStats(
      countryCodes: codes is List
          ? codes.map((value) => '$value').toList()
          : const [],
      cells: cells is List
          ? [
              for (final row in cells)
                if (row is List && row.length >= 2)
                  [_asInt(row[0]), _asInt(row[1])],
            ]
          : const [],
    );
  }
}

/// Earth's land area, the denominator for the explorations percentage.
const int worldLandKm2 = 148939063;

const double kmPerDegree = 111.32;
const double kmLatStep = 1 / kmPerDegree;

int kmLatIndex(double lat) => (lat / kmLatStep).floor();

double kmLngStep(double latCenter) {
  final cosLat = math.cos(latCenter * math.pi / 180);
  return kmLatStep / math.max(cosLat, 0.01);
}

int kmLngIndex(double lat, double lng) {
  final latCenter = (kmLatIndex(lat) + 0.5) * kmLatStep;
  return (lng / kmLngStep(latCenter)).floor();
}

double kmCellCenterLat(int latIndex) => (latIndex + 0.5) * kmLatStep;

double kmCellCenterLng(int latIndex, int lngIndex) {
  final lat = kmCellCenterLat(latIndex);
  return (lngIndex + 0.5) * kmLngStep(lat);
}

String formatGroupedInt(int value) {
  final negative = value < 0;
  final raw = value.abs().toString();
  final buf = StringBuffer();
  if (negative) buf.write('-');
  for (var i = 0; i < raw.length; i++) {
    final remaining = raw.length - i;
    if (i > 0 && remaining % 3 == 0) buf.write(',');
    buf.write(raw[i]);
  }
  return buf.toString();
}

String formatExplorationPercent(int cells) {
  if (cells <= 0) return '0%';
  final pct = cells / worldLandKm2 * 100;
  if (pct >= 10) return '${_trimFixed(pct, 0)}%';
  if (pct >= 1) return '${_trimFixed(pct, 1)}%';
  final exp = (math.log(pct) / math.ln10).floor();
  final digits = (1 - exp).clamp(0, 8).toInt();
  return '${_trimFixed(pct, digits)}%';
}

String _trimFixed(double value, int digits) {
  var text = value.toStringAsFixed(digits);
  if (!text.contains('.')) return text;
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return text;
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}
