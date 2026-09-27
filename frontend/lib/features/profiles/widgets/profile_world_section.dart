import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/themes/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/detail_screen_style.dart';
import '../../../shared/widgets/pulse_placeholder.dart';
import '../../../theme/map_chrome_theme.dart';
import '../exploration_stats.dart';
import 'world_map_painter.dart';

/// Countries and explorations Mercator cards for a profile.
class ProfileWorldSections extends StatelessWidget {
  const ProfileWorldSections({
    super.key,
    required this.exploration,
    required this.loading,
    required this.cardColor,
    this.countries,
  });

  final ExplorationStats exploration;
  final bool loading;
  final Color cardColor;

  /// Overrides the bundled world file. Tests pass an already completed future.
  final Future<List<WorldCountry>>? countries;

  @override
  Widget build(BuildContext context) {
    final count = exploration.countryCodes.length;
    final cells = exploration.cells.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorldMapCard(
          title: 'Countries',
          info: loading ? const [] : [TextSpan(text: '$count')],
          cardColor: cardColor,
          loading: loading,
          mode: WorldMapMode.countries,
          exploration: exploration,
          countries: countries,
        ),
        const SizedBox(height: 16),
        _WorldMapCard(
          title: 'Explorations',
          info: loading
              ? const []
              : [
                  TextSpan(
                    text:
                        '${formatGroupedInt(cells)} km² · ${formatExplorationPercent(cells)}',
                  ),
                ],
          cardColor: cardColor,
          loading: loading,
          mode: WorldMapMode.cells,
          exploration: exploration,
          countries: countries,
        ),
      ],
    );
  }
}

class _WorldMapCard extends StatelessWidget {
  const _WorldMapCard({
    required this.title,
    required this.info,
    required this.cardColor,
    required this.loading,
    required this.mode,
    required this.exploration,
    required this.countries,
  });

  final String title;
  final List<InlineSpan> info;
  final Color cardColor;
  final bool loading;
  final WorldMapMode mode;
  final ExplorationStats exploration;
  final Future<List<WorldCountry>>? countries;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: cardColor,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailSectionTitle(text: title, info: info),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 1,
              child: loading
                  ? const PulsePlaceholder.map(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    )
                  : MercatorWorldMap(
                      mode: mode,
                      visitedCodes: exploration.countryCodes,
                      cells: exploration.cells,
                      countries: countries,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class MercatorWorldMap extends StatefulWidget {
  const MercatorWorldMap({
    super.key,
    required this.mode,
    required this.visitedCodes,
    required this.cells,
    this.countries,
  });

  final WorldMapMode mode;
  final List<String> visitedCodes;
  final List<List<int>> cells;
  final Future<List<WorldCountry>>? countries;

  @override
  State<MercatorWorldMap> createState() => _MercatorWorldMapState();
}

class _MercatorWorldMapState extends State<MercatorWorldMap> {
  List<WorldCountry>? _countries;

  @override
  void initState() {
    super.initState();
    final countries = widget.countries ?? WorldCountryIndex.load();
    countries.then((loaded) {
      if (mounted) setState(() => _countries = loaded);
    });
  }

  @override
  Widget build(BuildContext context) {
    final countries = _countries;
    if (countries == null) {
      return const PulsePlaceholder.map(
        borderRadius: BorderRadius.all(Radius.circular(4)),
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(4)),
      child: CustomPaint(
        painter: WorldMapPainter(
          countries: countries,
          visitedCodes: widget.visitedCodes,
          cells: widget.cells,
          mode: widget.mode,
          land: isDark ? MapChromeTheme.mapLandDark : MapChromeTheme.mapLand,
          water: isDark ? const Color(0xFF1B242B) : const Color(0xFFD7E3EA),
          ridden: AppTheme.darkGreen,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Parsed Natural Earth countries, shared by both profile maps.
class WorldCountryIndex {
  WorldCountryIndex._();

  static Future<List<WorldCountry>>? _future;

  static Future<List<WorldCountry>> load() {
    return _future ??= _read();
  }

  static Future<List<WorldCountry>> _read() async {
    try {
      final raw = await rootBundle.loadString('assets/geo/countries.geojson');
      final json = jsonDecode(raw);
      if (json is! Map) return const [];
      return parseWorldCountries(Map<String, dynamic>.from(json));
    } catch (_) {
      return const [];
    }
  }
}

List<WorldCountry> parseWorldCountries(Map<String, dynamic> json) {
  final features = json['features'];
  if (features is! List) return const [];
  final countries = <WorldCountry>[];
  for (final feature in features) {
    if (feature is! Map) continue;
    final props = feature['properties'];
    final code = props is Map ? props['iso_a2'] : null;
    if (code is! String || code.length != 2) continue;
    final geometry = feature['geometry'];
    if (geometry is! Map) continue;
    final polygons = _polygons(Map<String, dynamic>.from(geometry));
    if (polygons.isEmpty) continue;
    countries.add(WorldCountry(code: code.toUpperCase(), polygons: polygons));
  }
  return countries;
}

List<List<List<List<double>>>> _polygons(Map<String, dynamic> geometry) {
  final type = geometry['type'];
  final coords = geometry['coordinates'];
  if (coords is! List) return const [];
  if (type == 'Polygon') {
    final poly = _polygon(coords);
    return poly.isEmpty ? const [] : [poly];
  }
  if (type == 'MultiPolygon') {
    final polys = <List<List<List<double>>>>[];
    for (final poly in coords) {
      if (poly is! List) continue;
      final rings = _polygon(poly);
      if (rings.isNotEmpty) polys.add(rings);
    }
    return polys;
  }
  return const [];
}

List<List<List<double>>> _polygon(List<dynamic> coords) {
  final rings = <List<List<double>>>[];
  for (final ring in coords) {
    if (ring is! List) continue;
    final points = <List<double>>[];
    for (final pt in ring) {
      if (pt is! List || pt.length < 2) continue;
      final lng = pt[0];
      final lat = pt[1];
      if (lng is! num || lat is! num) continue;
      points.add([lng.toDouble(), lat.toDouble()]);
    }
    if (points.length >= 3) rings.add(points);
  }
  return rings;
}
