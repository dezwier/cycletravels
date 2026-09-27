import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/profiles/exploration_stats.dart';
import 'package:cycle_travels/features/profiles/widgets/profile_world_section.dart';
import 'package:cycle_travels/features/profiles/widgets/world_overview_map.dart';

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

  test('a kilometre cell is a closed ring around its center', () {
    final latIndex = kmLatIndex(50.85);
    final lngIndex = kmLngIndex(50.85, 4.35);
    final ring = kmCellRing(latIndex, lngIndex);
    expect(ring.first, ring.last);
    expect(ring.length, 5);
    final lat = kmCellCenterLat(latIndex);
    final lng = kmCellCenterLng(latIndex, lngIndex);
    expect(lat, greaterThan(ring[0][1]));
    expect(lat, lessThan(ring[2][1]));
    expect(lng, greaterThan(ring[0][0]));
    expect(lng, lessThan(ring[1][0]));
  });

  test('the world frame crops Antarctica', () {
    expect(WorldMapFrame.south, greaterThan(-70));
    expect(WorldMapFrame.heightOverWidth, lessThan(0.8));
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
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileWorldSections(exploration: exploration),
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
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
