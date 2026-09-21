import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shared/cache/json_disk_cache.dart';

void main() {
  late Directory root;
  late JsonDiskCache cache;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cycle_travels_cache_');
    cache = JsonDiskCache(root: root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('writes gzipped json and reads it back', () async {
    await cache.write('users/abc/rides/list_all', {
      'items': [
        {'id': 'ride-1'},
      ],
      'total': 1,
    });
    final loaded = await cache.read('users/abc/rides/list_all');
    expect(loaded?['total'], 1);
    expect((loaded?['items'] as List).first['id'], 'ride-1');
    expect(root.listSync(recursive: true).whereType<File>(), isNotEmpty);
  });

  test('sanitizes key segments and returns null for a miss', () async {
    expect(await cache.read('missing/key'), isNull);
    await cache.write('users/a b/rides/list_x=1', {'ok': true});
    final loaded = await cache.read('users/a b/rides/list_x=1');
    expect(loaded?['ok'], isTrue);
  });

  test('deletePrefix removes a user tree and leaves siblings', () async {
    await cache.write('users/one/rides/list_all', {'n': 1});
    await cache.write('users/two/rides/list_all', {'n': 2});
    await cache.write('stories/list', {
      'items': ['kept'],
    });
    await cache.deletePrefix('users/one');
    expect(await cache.read('users/one/rides/list_all'), isNull);
    expect((await cache.read('users/two/rides/list_all'))?['n'], 2);
    expect((await cache.read('stories/list'))?['items'], ['kept']);
  });

  test('memory backend round-trips and isolates prefixes', () async {
    final memory = JsonDiskCache.memory();
    await memory.write('users/one/rides/list_all', {'n': 1});
    await memory.write('users/two/rides/list_all', {'n': 2});
    expect((await memory.read('users/one/rides/list_all'))?['n'], 1);
    await memory.deletePrefix('users/one');
    expect(await memory.read('users/one/rides/list_all'), isNull);
    expect((await memory.read('users/two/rides/list_all'))?['n'], 2);
  });
}
