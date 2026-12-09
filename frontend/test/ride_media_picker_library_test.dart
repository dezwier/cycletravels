import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'package:cycle_travels/features/rides/ride_media_library.dart';
import 'package:cycle_travels/features/rides/ride_media_window.dart';

void main() {
  final window = RideMediaWindow(
    start: DateTime(2026, 6, 1, 9),
    end: DateTime(2026, 6, 1, 12),
  );

  test('Android uses the system picker, iOS the gallery', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(RideMediaLibrary.device(), isA<PickerRideMediaLibrary>());
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(RideMediaLibrary.device(), isA<PhotoRideMediaLibrary>());
    debugDefaultTargetPlatformOverride = null;
  });

  test('picked items: kind from the file, dated from the ride start in pick order', () async {
    final library = PickerRideMediaLibrary(
      pick: () async => [
        XFile('/cache/a.jpg', mimeType: 'image/jpeg'),
        XFile('/cache/b.MP4'),
      ],
    );
    expect(library.userPicked, isTrue);
    expect(await library.requestAccess(), RideLibraryAccess.granted);
    final assets = await library.inWindow(window);
    expect([for (final a in assets) a.isVideo], [false, true]);
    expect(assets[0].capturedAt, window.start);
    expect(assets[1].capturedAt, window.start.add(const Duration(seconds: 1)));
    expect(assets.every((a) => window.contains(a.capturedAt)), isTrue);
    expect(assets[0].id, 'picked:/cache/a.jpg');
    expect(await assets[1].loadThumbnail(), isNull);
  });

  test('a cancelled picker gives nothing', () async {
    final library = PickerRideMediaLibrary(pick: () async => <XFile>[]);
    expect(await library.inWindow(window), isEmpty);
  });
}
