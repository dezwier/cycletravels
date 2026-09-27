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
  });

  final RidePeriodStats thisYear;
  final RidePeriodStats allTime;
  final RideCharts charts;
  final ExplorationStats exploration;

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
    );
  }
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
