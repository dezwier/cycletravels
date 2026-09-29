import 'dart:convert';
import 'dart:io';

import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/rides/ride_media.dart';
import 'package:cycle_travels/features/rides/ride_media_stage.dart';
import 'package:cycle_travels/features/routes/track_detail_page.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ride-media-stage');
  });

  tearDown(() async {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  testWidgets('square swaps the map for a carousel with dots', (tester) async {
    final items = [
      _image(dir, 'a', DateTime(2024, 6, 1, 8)),
      _image(dir, 'b', DateTime(2024, 6, 1, 9)),
    ];
    await tester.pumpWidget(_host(items));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ride-media-square')), findsOneWidget);
    expect(find.byKey(const ValueKey('ride-media-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('ride-media-carousel')), findsNothing);
    expect(find.byType(RideMediaDot), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ride-media-square')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ride-media-carousel')), findsOneWidget);
    expect(find.byKey(const ValueKey('ride-media-map-thumb')), findsOneWidget);
    expect(find.byType(RideMediaDot), findsNWidgets(2));
  });

  testWidgets('a single item has no dots', (tester) async {
    final items = [_image(dir, 'only', DateTime(2024, 6, 1, 8))];
    await tester.pumpWidget(_host(items));
    await tester.tap(find.byKey(const ValueKey('ride-media-square')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ride-media-carousel')), findsOneWidget);
    expect(find.byType(RideMediaDots), findsNothing);
    expect(find.byType(RideMediaDot), findsNothing);
  });

  testWidgets(
    'a ride with a time window shows add media in the overflow menu',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrackDetailPage(
            item: ActivityListItem(
              ride: MapRideInfo(
                id: 'ride-1',
                name: 'Morning',
                startedAt: DateTime(2024, 6, 1, 8),
                durationS: 3600,
              ),
            ),
            isRoute: false,
            onEdit: (_) {},
            loader: ({required id, required isRoute}) async {
              return const TrackDetail(
                id: 'ride-1',
                kind: 'ride',
                name: 'Morning',
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
      expect(find.text('Add media'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('detail-overflow-fab')));
      await tester.pump();

      expect(find.text('Add media'), findsOneWidget);
      expect(find.byIcon(Icons.add_a_photo_rounded), findsOneWidget);
    },
  );
}

Widget _host(List<RideMediaRecord> items) {
  return MaterialApp(
    home: Scaffold(body: _StageHost(items: items)),
  );
}

class _StageHost extends StatefulWidget {
  const _StageHost({required this.items});

  final List<RideMediaRecord> items;

  @override
  State<_StageHost> createState() => _StageHostState();
}

class _StageHostState extends State<_StageHost> {
  bool _showMedia = false;

  @override
  Widget build(BuildContext context) {
    return RideMediaStage(
      items: widget.items,
      showMedia: _showMedia,
      sheetHeight: 220,
      line: const [
        [4.0, 51.0],
        [4.2, 51.1],
      ],
      onToggle: () => setState(() => _showMedia = !_showMedia),
    );
  }
}

RideMediaRecord _image(Directory dir, String name, DateTime capturedAt) {
  final file = File('${dir.path}/$name.png')
    ..writeAsBytesSync(base64Decode(_png));
  return RideMediaRecord(
    activityId: 'ride-1',
    kind: 'image',
    capturedAt: capturedAt,
    localId: name,
    localPath: file.path,
  );
}

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
