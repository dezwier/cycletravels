import 'dart:async';
import 'dart:io';

import 'package:cycle_travels/features/rides/ride_media.dart';
import 'package:cycle_travels/features/rides/ride_media_store.dart';
import 'package:cycle_travels/shared/services/activity_media_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('local media shows before upload and survives a new store', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = await Directory.systemTemp.createTemp('ride-media-store');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final api = _Api();
    final store = RideMediaStore(api: api, prefs: prefs, directory: dir);
    final start = DateTime(2024, 6, 1, 8);
    final later = File('${dir.path}/later.jpg')..writeAsBytesSync([1, 2, 3]);
    final earlier = File('${dir.path}/earlier.jpg')
      ..writeAsBytesSync([4, 5, 6]);

    await store.enqueue('ride-1', [
      RideMediaDraft(
        source: later,
        kind: 'image',
        capturedAt: start.add(const Duration(hours: 1)),
      ),
      RideMediaDraft(source: earlier, kind: 'image', capturedAt: start),
    ]);

    final shown = store.forActivity('ride-1');
    expect(shown, hasLength(2));
    expect(shown.first.capturedAt, start);
    expect(shown.every((item) => item.pending), isTrue);
    expect(shown.first.url, isNull);
    expect(api.uploads, hasLength(1));

    final restoredApi = _Api();
    final restored = RideMediaStore(
      api: restoredApi,
      prefs: prefs,
      directory: dir,
    );
    final resume = restored.resume();
    await Future<void>.delayed(Duration.zero);
    expect(restored.forActivity('ride-1'), hasLength(2));
    expect(
      restored.forActivity('ride-1').every((item) => item.pending),
      isTrue,
    );

    final done = resume.timeout(const Duration(seconds: 2));
    await _drain([api, restoredApi]);
    await done;
  });

  test('reorder puts the chosen item first', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dir = await Directory.systemTemp.createTemp('ride-media-order');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final start = DateTime(2024, 6, 1, 8);
    final api = _Api([
      RideMediaRecord(
        activityId: 'ride-1',
        kind: 'image',
        capturedAt: start,
        serverId: 'first',
        sourceId: 'a',
        url: 'https://example.test/a.jpg',
      ),
      RideMediaRecord(
        activityId: 'ride-1',
        kind: 'image',
        capturedAt: start.add(const Duration(hours: 1)),
        serverId: 'second',
        sourceId: 'b',
        url: 'https://example.test/b.jpg',
      ),
    ]);
    final store = RideMediaStore(api: api, prefs: prefs, directory: dir);
    await store.refresh('ride-1');
    expect(store.forActivity('ride-1').first.serverId, 'first');

    await store.reorder('ride-1', ['second', 'first']);

    expect(store.forActivity('ride-1').map((item) => item.serverId).toList(), [
      'second',
      'first',
    ]);
    expect(api.lastOrder, ['second', 'first']);
  });
}

class _Api extends ActivityMediaApi {
  _Api([this.remote = const []]);

  final List<RideMediaRecord> remote;
  final uploads = <Completer<RideMediaRecord>>[];
  List<String>? lastOrder;

  @override
  Future<List<RideMediaRecord>> list(String activityId) async => remote;

  @override
  Future<void> reorder({
    required String activityId,
    required List<String> ids,
  }) async {
    lastOrder = ids;
  }

  @override
  Future<RideMediaRecord> upload({
    required String activityId,
    required File file,
    required DateTime capturedAt,
    required String kind,
    String? sourceAssetId,
    void Function(int sent, int total)? onProgress,
  }) {
    final completer = Completer<RideMediaRecord>();
    uploads.add(completer);
    return completer.future;
  }
}

void _finish(_Api api, String activityId, DateTime capturedAt) {
  for (final upload in api.uploads) {
    if (upload.isCompleted) continue;
    upload.complete(
      RideMediaRecord(
        activityId: activityId,
        kind: 'image',
        capturedAt: capturedAt,
        serverId: 'server-${upload.hashCode}',
        url: 'https://example.test/$activityId.jpg',
      ),
    );
  }
}

Future<void> _drain(List<_Api> apis) async {
  final capturedAt = DateTime(2024, 6, 1, 8);
  for (var i = 0; i < 8; i++) {
    for (final api in apis) {
      _finish(api, 'ride-1', capturedAt);
    }
    await pumpEventQueue();
  }
}
