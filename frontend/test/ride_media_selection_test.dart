import 'dart:typed_data';

import 'package:cycle_travels/features/rides/ride_media.dart';
import 'package:cycle_travels/features/rides/ride_media_library.dart';
import 'package:cycle_travels/features/rides/ride_media_picker_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2024, 6, 1, 8);

  test('marks library items that are already on the ride', () {
    final photo = _asset('photo-1', start);
    final video = _asset('clip-1', start.add(const Duration(minutes: 20)), video: true);
    final other = _asset('photo-2', start.add(const Duration(hours: 1)));
    final attached = attachedLibraryMedia(
      [photo, video, other],
      [
        RideMediaRecord(
          activityId: 'ride',
          kind: 'image',
          capturedAt: start,
          serverId: 'saved-photo',
          sourceId: 'photo-1',
        ),
        RideMediaRecord(
          activityId: 'ride',
          kind: 'video',
          capturedAt: start.add(const Duration(minutes: 20)),
          serverId: 'saved-clip',
        ),
      ],
    );
    expect(attached['photo-1']?.serverId, 'saved-photo');
    expect(attached['clip-1']?.serverId, 'saved-clip');
    expect(attached.containsKey('photo-2'), isFalse);
  });
}

RideLibraryAsset _asset(String id, DateTime at, {bool video = false}) {
  return RideLibraryAsset(
    id: id,
    isVideo: video,
    capturedAt: at,
    duration: Duration.zero,
    width: 3000,
    height: 4000,
    loadThumbnail: () async => Uint8List(0),
    loadFile: () async => null,
  );
}
