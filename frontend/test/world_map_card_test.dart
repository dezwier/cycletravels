import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/profiles/exploration_stats.dart';
import 'package:cycle_travels/features/profiles/widgets/profile_world_section.dart';
import 'package:cycle_travels/features/profiles/widgets/world_map_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('kilometre cell center stays in the same cell', () {
    final latIndex = kmLatIndex(50.85);
    final lngIndex = kmLngIndex(50.85, 4.35);
    final lat = kmCellCenterLat(latIndex);
    final lng = kmCellCenterLng(latIndex, lngIndex);
    expect(kmLatIndex(lat), latIndex);
    expect(kmLngIndex(lat, lng), lngIndex);
  });

  test('a few thousand square kilometres do not format as zero percent', () {
    expect(formatGroupedInt(1240), '1,240');
    expect(formatExplorationPercent(0), '0%');
    expect(formatExplorationPercent(1240), '0.00083%');
  });

  testWidgets('section titles show country count and explored area', (
    tester,
  ) async {
    const exploration = ExplorationStats(
      countryCodes: ['BE', 'FR'],
      cells: [
        [1, 2],
        [3, 4],
        [5, 6],
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileWorldSections(
              exploration: exploration,
              loading: false,
              cardColor: Colors.white,
              countries: Future.value(const <WorldCountry>[]),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Countries · 2'), findsOneWidget);
    expect(
      find.text(
        'Explorations · ${formatGroupedInt(3)} km² · ${formatExplorationPercent(3)}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('world painter builds for an empty map and for a few cells', (
    tester,
  ) async {
    const country = WorldCountry(
      code: 'ZZ',
      polygons: [
        [
          [
            [0, 0],
            [10, 0],
            [10, 10],
            [0, 10],
          ],
        ],
      ],
    );
    Future<void> paint(WorldMapPainter painter) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              height: 120,
              child: CustomPaint(
                painter: painter,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
    }

    await paint(
      const WorldMapPainter(
        countries: [],
        visitedCodes: [],
        cells: [],
        mode: WorldMapMode.cells,
        land: Color(0xFFD2D6D0),
        water: Color(0xFFD7E3EA),
        ridden: Color(0xFF5E8B73),
      ),
    );
    await paint(
      const WorldMapPainter(
        countries: [country],
        visitedCodes: ['ZZ'],
        cells: [
          [100, 20],
          [100, 21],
          [140, -4],
        ],
        mode: WorldMapMode.countries,
        land: Color(0xFFD2D6D0),
        water: Color(0xFFD7E3EA),
        ridden: Color(0xFF5E8B73),
      ),
    );
    await paint(
      const WorldMapPainter(
        countries: [country],
        visitedCodes: ['ZZ'],
        cells: [
          [100, 20],
          [100, 21],
          [140, -4],
        ],
        mode: WorldMapMode.cells,
        land: Color(0xFFD2D6D0),
        water: Color(0xFFD7E3EA),
        ridden: Color(0xFF5E8B73),
      ),
    );
  });
}
