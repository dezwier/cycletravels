import 'package:cycle_travels/features/profiles/more_stats_store.dart';
import 'package:cycle_travels/features/profiles/ride_stats.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reopening uses the cache until rides change', () async {
    var calls = 0;
    final cache = AppCache.memory();
    final source = _Source(() {
      calls++;
      return _payload(km: calls);
    });
    final store = MoreStatsStore.forTest(cache: cache, source: source);

    await store.ensure();
    await store.ensure();
    expect(calls, 1);
    expect(_km(store), 1);

    final again = MoreStatsStore.forTest(cache: cache, source: source);
    await again.ensure();
    expect(calls, 1);
    expect(_km(again), 1);

    await again.ridesChanged();
    expect(calls, 2);
    expect(_km(again), 2);
  });

  test('a failed refresh keeps the cached sheet', () async {
    var calls = 0;
    final store = MoreStatsStore.forTest(
      cache: AppCache.memory(),
      source: _Source(() {
        calls++;
        if (calls > 1) throw Exception('offline');
        return _payload(km: 4);
      }),
    );

    await store.ensure();
    await store.ridesChanged();
    expect(calls, 2);
    expect(store.failed, isFalse);
    expect(_km(store), 4);
  });
}

Map<String, dynamic> _payload({required num km}) {
  return {
    'this_year': {'km': km},
    'all_time': {'km': km},
    'charts': {'today_doy': 1, 'years': [], 'heatmaps': []},
    'exploration': {'country_codes': <String>[], 'cells': <List<int>>[]},
    'best_efforts': <String, dynamic>{},
    'evolution': <Map<String, dynamic>>[],
  };
}

num _km(MoreStatsStore store) {
  return RideStatsPayload.fromJson(store.raw!).allTime.km;
}

class _Source implements MoreStatsSource {
  _Source(this._fetch);

  final Map<String, dynamic> Function() _fetch;

  @override
  Future<Map<String, dynamic>> fetch() async => _fetch();
}
