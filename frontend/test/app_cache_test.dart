import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shared/cache/app_cache.dart';

void main() {
  test('memory json round-trips and shares the image manager config', () async {
    final cache = AppCache.memory();
    await cache.write('users/one/tracks/ride_1', {'id': 'ride-1'});
    final loaded = await cache.read('users/one/tracks/ride_1');
    expect(loaded?['id'], 'ride-1');
    expect(AppCache.imageCacheKey, 'cycleTravelsImages');
    expect(AppCache.stalePeriod, const Duration(days: 30));
    expect(AppCache.maxNrOfCacheObjects, 200);
  });

  test('deletePrefix wipes a user tree', () async {
    final cache = AppCache.memory();
    await cache.write('users/one/tracks/ride_1', {'n': 1});
    await cache.write('users/two/tracks/ride_2', {'n': 2});
    await cache.deletePrefix('users/one');
    expect(await cache.read('users/one/tracks/ride_1'), isNull);
    expect((await cache.read('users/two/tracks/ride_2'))?['n'], 2);
  });
}
