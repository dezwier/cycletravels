import 'package:cycle_travels/features/rides/ride_media_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preview size keeps a portrait photo taller than it is wide', () {
    final size = rideMediaPreviewSize(3024, 4032);
    expect(size.width, lessThan(size.height));
    expect(size.height, rideMediaPreviewMaxSide);
    expect(rideMediaAspectRatio(3024, 4032), closeTo(3024 / 4032, 0.0001));
  });

  test('preview size keeps a landscape photo wider than it is tall', () {
    final size = rideMediaPreviewSize(4032, 3024);
    expect(size.height, lessThan(size.width));
    expect(size.width, rideMediaPreviewMaxSide);
  });
}
