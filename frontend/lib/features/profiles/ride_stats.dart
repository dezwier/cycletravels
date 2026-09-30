import 'exploration_stats.dart';

class RidePeriodStats {
  const RidePeriodStats({
    required this.trips,
    required this.km,
    required this.elevationM,
    required this.countries,
    required this.days,
    required this.tiles,
    required this.durationS,
    required this.avgKmh,
  });

  final int trips;
  final double km;
  final double elevationM;
  final int countries;
  final int days;
  final int tiles;
  final int durationS;
  final double avgKmh;

  static const empty = RidePeriodStats(
    trips: 0,
    km: 0,
    elevationM: 0,
    countries: 0,
    days: 0,
    tiles: 0,
    durationS: 0,
    avgKmh: 0,
  );

  factory RidePeriodStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    return RidePeriodStats(
      trips: _asInt(json['trips']),
      km: _asDouble(json['km']),
      elevationM: _asDouble(json['elevation_m']),
      countries: _asInt(json['countries']),
      days: _asInt(json['days']),
      tiles: _asInt(json['tiles']),
      durationS: _asInt(json['duration_s']),
      avgKmh: _asDouble(json['avg_kmh']),
    );
  }

  factory RidePeriodStats.fromRides(
    Iterable<
      ({
        DateTime? startedAt,
        double? distanceM,
        int? durationS,
        double? elevationM,
      })
    >
    rides,
  ) {
    var trips = 0;
    var distanceM = 0.0;
    var elevationM = 0.0;
    var durationS = 0;
    var timedDistanceM = 0.0;
    final days = <String>{};
    for (final ride in rides) {
      trips += 1;
      final meters = ride.distanceM ?? 0;
      distanceM += meters;
      elevationM += ride.elevationM ?? 0;
      final seconds = ride.durationS ?? 0;
      if (seconds > 0) {
        durationS += seconds;
        timedDistanceM += meters;
      }
      final started = ride.startedAt;
      if (started != null) {
        final utc = started.toUtc();
        days.add('${utc.year}-${utc.month}-${utc.day}');
      }
    }
    final km = distanceM / 1000.0;
    final avgKmh = durationS > 0
        ? (timedDistanceM / 1000.0) / (durationS / 3600.0)
        : 0.0;
    return RidePeriodStats(
      trips: trips,
      km: double.parse(km.toStringAsFixed(1)),
      elevationM: double.parse(elevationM.toStringAsFixed(1)),
      countries: 0,
      days: days.length,
      tiles: 0,
      durationS: durationS,
      avgKmh: double.parse(avgKmh.toStringAsFixed(1)),
    );
  }
}

class YearCumulative {
  const YearCumulative({
    required this.year,
    required this.cumulativeKm,
    required this.kmAtToday,
  });

  final int year;
  final List<double> cumulativeKm;
  final double kmAtToday;

  factory YearCumulative.fromJson(Map<String, dynamic> json) {
    final raw = json['cumulative_km'];
    return YearCumulative(
      year: _asInt(json['year']),
      cumulativeKm: raw is List
          ? raw.map((value) => _asDouble(value)).toList()
          : const [],
      kmAtToday: _asDouble(json['km_at_today']),
    );
  }
}

class RideHeatmapData {
  const RideHeatmapData({
    required this.year,
    required this.start,
    required this.cells,
  });

  final int year;
  final DateTime start;
  final List<double?> cells;

  factory RideHeatmapData.fromJson(Map<String, dynamic>? json) {
    final nowYear = DateTime.now().year;
    if (json == null) {
      return RideHeatmapData(
        year: nowYear,
        start: DateTime(nowYear),
        cells: const [],
      );
    }
    final rawCells = json['cells'];
    final start = DateTime.tryParse('${json['start']}') ?? DateTime(nowYear);
    return RideHeatmapData(
      year: _asInt(json['year'], fallback: start.year),
      start: start,
      cells: rawCells is List
          ? rawCells
                .map((value) => value == null ? null : _asDouble(value))
                .toList()
          : const [],
    );
  }
}

class RideCharts {
  const RideCharts({
    required this.todayDoy,
    required this.years,
    required this.heatmaps,
  });

  final int todayDoy;
  final List<YearCumulative> years;
  final List<RideHeatmapData> heatmaps;

  static RideCharts empty() {
    return const RideCharts(todayDoy: 1, years: [], heatmaps: []);
  }

  factory RideCharts.fromJson(Map<String, dynamic>? json) {
    if (json == null) return RideCharts.empty();
    final years = json['years'];
    final heatmaps = json['heatmaps'] ?? json['heatmap'];
    return RideCharts(
      todayDoy: _asInt(json['today_doy'], fallback: 1),
      years: years is List
          ? years
                .whereType<Map>()
                .map(
                  (row) =>
                      YearCumulative.fromJson(Map<String, dynamic>.from(row)),
                )
                .toList()
          : const [],
      heatmaps: _parseHeatmaps(heatmaps),
    );
  }
}

List<RideHeatmapData> _parseHeatmaps(dynamic raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((row) => RideHeatmapData.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }
  if (raw is Map) {
    return [RideHeatmapData.fromJson(Map<String, dynamic>.from(raw))];
  }
  return const [];
}

class RideStatsPayload {
  const RideStatsPayload({
    required this.thisYear,
    required this.allTime,
    required this.charts,
    this.exploration = ExplorationStats.empty,
    this.bestEfforts = BestEfforts.empty,
    this.evolution = const [],
  });

  final RidePeriodStats thisYear;
  final RidePeriodStats allTime;
  final RideCharts charts;
  final ExplorationStats exploration;
  final BestEfforts bestEfforts;
  final List<EvolutionPoint> evolution;

  static final empty = RideStatsPayload(
    thisYear: RidePeriodStats.empty,
    allTime: RidePeriodStats.empty,
    charts: RideCharts.empty(),
  );

  factory RideStatsPayload.fromJson(Map<String, dynamic> json) {
    return RideStatsPayload(
      thisYear: RidePeriodStats.fromJson(
        json['this_year'] as Map<String, dynamic>?,
      ),
      allTime: RidePeriodStats.fromJson(
        json['all_time'] as Map<String, dynamic>?,
      ),
      charts: RideCharts.fromJson(json['charts'] as Map<String, dynamic>?),
      exploration: ExplorationStats.fromJson(
        json['exploration'] as Map<String, dynamic>?,
      ),
      bestEfforts: BestEfforts.fromJson(_asMap(json['best_efforts'])),
      evolution: _parseEvolution(json['evolution']),
    );
  }
}

class DistanceEffort {
  const DistanceEffort({
    required this.activityId,
    required this.distanceM,
    this.startedAt,
    this.name,
  });

  final String activityId;
  final DateTime? startedAt;
  final String? name;
  final double distanceM;

  static DistanceEffort? fromJson(Map<String, dynamic>? json) {
    final id = _asString(json?['activity_id']);
    if (json == null || id == null) return null;
    return DistanceEffort(
      activityId: id,
      startedAt: _asDateTime(json['started_at']),
      name: _asString(json['name']),
      distanceM: _asDouble(json['distance_m']),
    );
  }
}

class ElevationEffort {
  const ElevationEffort({
    required this.activityId,
    required this.elevationM,
    this.startedAt,
    this.name,
  });

  final String activityId;
  final DateTime? startedAt;
  final String? name;
  final double elevationM;

  static ElevationEffort? fromJson(Map<String, dynamic>? json) {
    final id = _asString(json?['activity_id']);
    if (json == null || id == null) return null;
    return ElevationEffort(
      activityId: id,
      startedAt: _asDateTime(json['started_at']),
      name: _asString(json['name']),
      elevationM: _asDouble(json['elevation_m']),
    );
  }
}

class FastestEffort {
  const FastestEffort({
    required this.activityId,
    required this.distanceM,
    required this.elapsedS,
    this.startedAt,
    this.name,
  });

  final String activityId;
  final DateTime? startedAt;
  final String? name;
  final double distanceM;
  final double elapsedS;

  static FastestEffort? fromJson(Map<String, dynamic>? json) {
    final id = _asString(json?['activity_id']);
    if (json == null || id == null) return null;
    return FastestEffort(
      activityId: id,
      startedAt: _asDateTime(json['started_at']),
      name: _asString(json['name']),
      distanceM: _asDouble(json['distance_m']),
      elapsedS: _asDouble(json['elapsed_s']),
    );
  }
}

class RollingEffort {
  const RollingEffort({
    required this.activityId,
    required this.days,
    required this.km,
    required this.endedOn,
    this.startedAt,
    this.name,
  });

  final String activityId;
  final DateTime? startedAt;
  final String? name;
  final int days;
  final double km;
  final DateTime endedOn;

  static RollingEffort? fromJson(Map<String, dynamic>? json) {
    final id = _asString(json?['activity_id']);
    final endedOn = _asDateTime(json?['ended_on']);
    if (json == null || id == null || endedOn == null) return null;
    return RollingEffort(
      activityId: id,
      startedAt: _asDateTime(json['started_at']),
      name: _asString(json['name']),
      days: _asInt(json['days']),
      km: _asDouble(json['km']),
      endedOn: endedOn,
    );
  }
}

class BestEfforts {
  const BestEfforts({
    this.longest,
    this.biggest,
    this.fastest20k,
    this.fastest50k,
    this.fastest100k,
    this.km7d,
    this.km30d,
  });

  final DistanceEffort? longest;
  final ElevationEffort? biggest;
  final FastestEffort? fastest20k;
  final FastestEffort? fastest50k;
  final FastestEffort? fastest100k;
  final RollingEffort? km7d;
  final RollingEffort? km30d;

  static const empty = BestEfforts();

  factory BestEfforts.fromJson(Map<String, dynamic>? json) {
    if (json == null) return empty;
    return BestEfforts(
      longest: DistanceEffort.fromJson(_asMap(json['longest'])),
      biggest: ElevationEffort.fromJson(_asMap(json['biggest'])),
      fastest20k: FastestEffort.fromJson(_asMap(json['fastest_20k'])),
      fastest50k: FastestEffort.fromJson(_asMap(json['fastest_50k'])),
      fastest100k: FastestEffort.fromJson(_asMap(json['fastest_100k'])),
      km7d: RollingEffort.fromJson(_asMap(json['km_7d'])),
      km30d: RollingEffort.fromJson(_asMap(json['km_30d'])),
    );
  }
}

class EvolutionPoint {
  const EvolutionPoint({
    required this.id,
    required this.startedAt,
    this.distanceM,
    this.elevationM,
    this.avgKmh,
    this.avgHr,
    this.avgPower,
  });

  final String id;
  final DateTime startedAt;
  final double? distanceM;
  final double? elevationM;
  final double? avgKmh;
  final double? avgHr;
  final double? avgPower;

  static EvolutionPoint? fromJson(Map<String, dynamic>? json) {
    final id = _asString(json?['id']);
    final startedAt = _asDateTime(json?['started_at']);
    if (json == null || id == null || startedAt == null) return null;
    return EvolutionPoint(
      id: id,
      startedAt: startedAt,
      distanceM: _asDoubleOrNull(json['distance_m']),
      elevationM: _asDoubleOrNull(json['elevation_m']),
      avgKmh: _asDoubleOrNull(json['avg_kmh']),
      avgHr: _asDoubleOrNull(json['avg_hr']),
      avgPower: _asDoubleOrNull(json['avg_power']),
    );
  }
}

List<EvolutionPoint> _parseEvolution(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .map((row) => EvolutionPoint.fromJson(_asMap(row)))
      .whereType<EvolutionPoint>()
      .toList();
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String? _asString(dynamic value) {
  if (value == null) return null;
  final text = '$value'.trim();
  if (text.isEmpty || text == 'null') return null;
  return text;
}

DateTime? _asDateTime(dynamic value) {
  final text = _asString(value);
  if (text == null) return null;
  if (!text.contains('T') && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
    final parts = text.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
  return DateTime.tryParse(text);
}

double? _asDoubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}

double _asDouble(dynamic value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}

String formatRideDuration(int seconds) {
  if (seconds <= 0) return '0h';
  final totalHours = seconds ~/ 3600;
  final days = totalHours ~/ 24;
  final hours = totalHours % 24;
  if (days > 0 && hours > 0) return '${days}d ${hours}h';
  if (days > 0) return '${days}d';
  if (hours > 0) return '${hours}h';
  return '${(seconds % 3600) ~/ 60}m';
}

String formatRideElevation(double meters) {
  if (meters > 10000) {
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
  return '${meters.round()} m';
}

String formatRideNumber(num value, {int decimals = 1}) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(decimals);
}

String formatEffortClock(num seconds) {
  final total = seconds.round();
  if (total <= 0) return '0:00';
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$ss';
  }
  return '$minutes:$ss';
}
