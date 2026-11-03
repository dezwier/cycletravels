import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/routes/route_builder_controller.dart';
import 'package:cycle_travels/features/routes/surface_mix_chart.dart';
import 'package:cycle_travels/features/routes/distance_series_chart.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';
import 'package:cycle_travels/features/routes/track_detail_page.dart';
import 'package:cycle_travels/features/routes/track_detail_store.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/shared/widgets/detail_screen_style.dart';
import 'package:cycle_travels/shell/shell_overlay_panel.dart';

void main() {
  testWidgets('detail screen shows surface percentages and edit seed', (
    tester,
  ) async {
    TrackBuilderSeed? seed;
    final item = ActivityListItem(
      ride: const MapRideInfo(
        id: 'ride-1',
        name: 'Morning loop',
        distanceM: 12000,
        durationS: 2400,
        elevationM: 80,
      ),
      preview: const [
        [4.0, 51.0],
        [4.2, 51.1],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellOverlayPanel(
            onClose: () {},
            actions: [
              TextButton(onPressed: () {}, child: const Text('Dismiss')),
            ],
            child: TrackDetailPage(
              item: item,
              isRoute: false,
              onEdit: (value) => seed = value,
              loader: ({required id, required isRoute}) async {
                return const TrackDetail(
                  id: 'ride-1',
                  kind: 'ride',
                  name: 'Morning loop',
                  distanceM: 12000,
                  durationS: 2400,
                  elevationM: 80,
                  elevationLossM: 70,
                  coordinates: [
                    [4.0, 51.0],
                    [4.1, 51.05],
                    [4.2, 51.1],
                  ],
                  waypoints: [
                    [4.0, 51.0],
                    [4.2, 51.1],
                  ],
                  elevationProfile: [
                    ElevationSample(
                      distanceM: 0,
                      elevationM: 10,
                      surface: 'paved',
                    ),
                    ElevationSample(
                      distanceM: 800,
                      elevationM: 30,
                      surface: 'gravel',
                    ),
                    ElevationSample(
                      distanceM: 1000,
                      elevationM: 20,
                      surface: 'gravel',
                    ),
                  ],
                  surfaceMix: [
                    SurfaceShare(
                      surface: 'paved',
                      distanceM: 250,
                      fraction: 0.25,
                    ),
                    SurfaceShare(
                      surface: 'gravel',
                      distanceM: 750,
                      fraction: 0.75,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Morning loop'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('12 km'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('12 km'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Elevation'), findsOneWidget);
    expect(find.text('Elev loss'), findsNothing);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Est. time'), findsNothing);
    expect(find.text('80 m'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('25%'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Paved'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Waypoints'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Waypoints'), findsOneWidget);
    expect(find.byIcon(Icons.flag_rounded), findsWidgets);
    expect(find.byIcon(Icons.sports_score_rounded), findsWidgets);
    expect(find.textContaining('51.00000'), findsNothing);
    expect(find.byType(SurfaceMixChart), findsOneWidget);
    expect(find.textContaining('80 m'), findsWidgets);
    expect(find.textContaining(' 70 m'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    expect(find.textContaining('gained'), findsNothing);
    expect(find.textContaining('lost'), findsNothing);
    expect(find.text('Heart rate'), findsNothing);
    expect(find.text('Power'), findsNothing);
    expect(find.text('Surface'), findsOneWidget);
    expect(find.text('Waypoints'), findsOneWidget);
    expect(find.byType(DetailSectionCard), findsNWidgets(3));

    final state = tester.state<TrackDetailPageState>(
      find.byType(TrackDetailPage),
    );
    state.edit();
    expect(seed, isNotNull);
    expect(seed!.routeId, isNull);
    expect(seed!.title, 'Morning loop');
    expect(seed!.waypoints.length, greaterThanOrEqualTo(2));
    expect(seed!.waypoints.first.lat, 51.0);
    expect(seed!.waypoints.last.lng, 4.2);
  });

  testWidgets('detail screen shows heart rate and power under elevation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final item = ActivityListItem(
      ride: const MapRideInfo(
        id: 'ride-1',
        name: 'Morning loop',
        distanceM: 12000,
        durationS: 2400,
        elevationM: 80,
      ),
      preview: const [
        [4.0, 51.0],
        [4.2, 51.1],
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellOverlayPanel(
            onClose: () {},
            actions: [
              TextButton(onPressed: () {}, child: const Text('Dismiss')),
            ],
            child: TrackDetailPage(
              item: item,
              isRoute: false,
              onEdit: (_) {},
              loader: ({required id, required isRoute}) async {
                return const TrackDetail(
                  id: 'ride-1',
                  kind: 'ride',
                  name: 'Morning loop',
                  distanceM: 12000,
                  durationS: 2400,
                  elevationM: 80,
                  elevationLossM: 40,
                  coordinates: [
                    [4.0, 51.0],
                    [4.2, 51.1],
                  ],
                  elevationProfile: [
                    ElevationSample(distanceM: 0, elevationM: 10),
                    ElevationSample(distanceM: 1000, elevationM: 20),
                  ],
                  speedProfile: [
                    SensorSample(distanceM: 0, value: 22),
                    SensorSample(distanceM: 1000, value: 28),
                  ],
                  hrProfile: [
                    SensorSample(distanceM: 0, value: 140),
                    SensorSample(distanceM: 1000, value: 155),
                  ],
                  powerProfile: [
                    SensorSample(distanceM: 0, value: 180),
                    SensorSample(distanceM: 1000, value: 220),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.drag(
      find.byKey(const ValueKey('map-detail-sheet-handle')),
      const Offset(0, -1600),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('40 m'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Power'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('avg 25 km/h · max 28 km/h'), findsOneWidget);
    expect(find.textContaining('avg 148 bpm · max 155 bpm'), findsOneWidget);
    final speedTitle = tester.widget<Text>(find.textContaining('avg 25 km/h'));
    final speedInfo =
        (speedTitle.textSpan! as TextSpan).children!.last as TextSpan;
    expect(speedInfo.style!.color, Colors.black54);
    expect(speedInfo.style!.fontWeight, FontWeight.w500);
    expect(find.text('Power'), findsOneWidget);
    expect(find.byKey(const ValueKey('speed-chart')), findsOneWidget);
    expect(find.byKey(const ValueKey('heart-rate-chart')), findsOneWidget);
    expect(find.byKey(const ValueKey('power-chart')), findsOneWidget);
    expect(find.byType(DistanceSeriesChart), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('Heart rate-plot')));
    await tester.pump();
    final state = tester.state<TrackDetailPageState>(
      find.byType(TrackDetailPage),
    );
    expect(state.debugCursor, isNotNull);
    expect(state.debugCursor!.heartRateBpm, isNotNull);
    expect(state.debugCursor!.powerW, isNotNull);
    expect(state.debugCursor!.speedKmh, isNotNull);
    expect(find.textContaining('bpm'), findsWidgets);
    final heartOverlay = find.descendant(
      of: find.byKey(const ValueKey('heart-rate-chart')),
      matching: find.byType(RouteCursorReadout),
    );
    expect(heartOverlay, findsOneWidget);
    expect(
      find.descendant(of: heartOverlay, matching: find.textContaining('km/h')),
      findsNothing,
    );
    expect(
      find.descendant(of: heartOverlay, matching: find.textContaining('W')),
      findsNothing,
    );
  });

  testWidgets('detail screen shows disk cache then network mix', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    addTearDown(AuthService.logout);
    final cache = AppCache.memory();
    final pending = Completer<TrackDetail>();
    final previous = TrackDetailStore.instance;
    TrackDetailStore.instance = TrackDetailStore.forTest(
      cache: cache,
      source: _PendingTrackSource(pending),
    );
    addTearDown(() => TrackDetailStore.instance = previous);

    await cache.write(
      'users/user-1/tracks/ride_ride-1',
      _detail(fraction: 0.1).toJson(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellOverlayPanel(
            onClose: () {},
            actions: [
              TextButton(onPressed: () {}, child: const Text('Dismiss')),
            ],
            child: TrackDetailPage(
              item: ActivityListItem(
                ride: const MapRideInfo(
                  id: 'ride-1',
                  name: 'Morning loop',
                  distanceM: 12000,
                  durationS: 2400,
                  elevationM: 80,
                ),
              ),
              isRoute: false,
              onEdit: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('10%'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('10%'), findsOneWidget);

    pending.complete(_detail(fraction: 0.25));
    await tester.pump();
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('25%'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('ride more button opens add media and make route', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    addTearDown(AuthService.logout);

    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TrackDetailPage(
          item: ActivityListItem(
            ride: MapRideInfo(
              id: 'ride-1',
              name: 'Morning loop',
              startedAt: DateTime(2024, 6, 1, 8),
              durationS: 3600,
            ),
            preview: const [
              [4.0, 51.0],
              [4.2, 51.1],
            ],
          ),
          isRoute: false,
          onEdit: (_) => edited = true,
          loader: ({required id, required isRoute}) async {
            return const TrackDetail(
              id: 'ride-1',
              kind: 'ride',
              name: 'Morning loop',
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsNothing);
    expect(find.text('Make route'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('detail-overflow-fab')));
    await tester.pump();

    expect(find.text('Add to travel'), findsOneWidget);
    expect(find.text('Add media'), findsOneWidget);
    expect(find.text('Make route'), findsOneWidget);

    await tester.tap(find.text('Make route'));
    await tester.pump();
    expect(edited, isTrue);
    expect(find.text('Make route'), findsNothing);
  });

  testWidgets('route view keeps edit and offers add to planned travel', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.login('user-1', accessToken: 'token');
    addTearDown(AuthService.logout);

    await tester.pumpWidget(
      MaterialApp(
        home: TrackDetailPage(
          item: const ActivityListItem(
            ride: MapRideInfo(id: 'route-1', name: 'Loop', provider: 'route'),
          ),
          isRoute: true,
          onEdit: (_) {},
          loader: ({required id, required isRoute}) async {
            return const TrackDetail(
              id: 'route-1',
              kind: 'route',
              name: 'Loop',
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-overflow-fab')));
    await tester.pump();

    expect(find.text('Add to planned travel'), findsOneWidget);
  });
}

class _PendingTrackSource implements TrackDetailSource {
  _PendingTrackSource(this.pending);

  final Completer<TrackDetail> pending;

  @override
  Future<TrackDetail> fetchDetail({required String id, required bool isRoute}) {
    return pending.future;
  }
}

TrackDetail _detail({required double fraction}) {
  return TrackDetail(
    id: 'ride-1',
    kind: 'ride',
    name: 'Morning loop',
    distanceM: 12000,
    durationS: 2400,
    elevationM: 80,
    elevationLossM: 70,
    coordinates: const [
      [4.0, 51.0],
      [4.2, 51.1],
    ],
    waypoints: const [
      [4.0, 51.0],
      [4.2, 51.1],
    ],
    elevationProfile: const [
      ElevationSample(distanceM: 0, elevationM: 10, surface: 'paved'),
      ElevationSample(distanceM: 1000, elevationM: 20, surface: 'gravel'),
    ],
    surfaceMix: [
      SurfaceShare(
        surface: 'paved',
        distanceM: 1000 * fraction,
        fraction: fraction,
      ),
      SurfaceShare(
        surface: 'gravel',
        distanceM: 1000 * (1 - fraction),
        fraction: 1 - fraction,
      ),
    ],
  );
}
