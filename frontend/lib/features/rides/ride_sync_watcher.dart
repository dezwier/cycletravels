import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import '../health/apple_health_collector.dart';

/// Polls provider sync jobs and bumps [RideMapRefresh] as new rides arrive.
///
/// Started from the app shell so Rides chrome Sync still updates the map
/// even when Settings is closed.
class RideSyncWatcher extends ChangeNotifier with WidgetsBindingObserver {
  RideSyncWatcher({ActivityApiService? api, AppleHealthCollector? health})
    : _api = api ?? ActivityApiService(),
      _health = health ?? createAppleHealthCollector();

  static RideSyncWatcher? _instance;
  static RideSyncWatcher get instance => _instance ??= RideSyncWatcher();
  static set instance(RideSyncWatcher value) => _instance = value;

  static const _active = {'pending', 'running', 'cancelling'};
  static const _healthCooldown = Duration(minutes: 12);

  final ActivityApiService _api;
  final AppleHealthCollector _health;
  final Map<String, int> _importedByProvider = {};
  Timer? _poll;
  bool _started = false;
  bool _healthBusy = false;
  DateTime? _lastHealthAutoCheck;
  AppLifecycleListener? _lifecycle;

  List<Map<String, dynamic>> integrations = [];
  bool loading = true;
  String? error;
  Map<String, dynamic>? healthJob;

  bool get hasActiveJob =>
      integrations.any((item) {
        final job = item['job'] as Map<String, dynamic>?;
        return job != null && _active.contains(job['status']);
      }) ||
      _healthBusy;

  String? get chromeMessage {
    if (_healthBusy) {
      return healthJob?['message'] as String? ?? 'Reading Apple Health';
    }
    for (final item in integrations) {
      final job = item['job'] as Map<String, dynamic>?;
      if (job == null) continue;
      if (!_active.contains(job['status'])) continue;
      final message = job['message'] as String?;
      if (message != null && message.isNotEmpty) return message;
      return 'Syncing';
    }
    return null;
  }

  Map<String, dynamic>? itemFor(String provider) {
    for (final item in integrations) {
      final account = item['account'] as Map<String, dynamic>?;
      if (account?['provider'] == provider) {
        if (provider == 'apple_health' && healthJob != null) {
          return {...item, 'job': healthJob};
        }
        return item;
      }
    }
    return null;
  }

  bool get appleHealthConnected {
    final item = itemFor('apple_health');
    final account = item?['account'] as Map<String, dynamic>?;
    return account?['connected'] == true;
  }

  DateTime? appleHealthLastSynced() {
    final item = itemFor('apple_health');
    final account = item?['account'] as Map<String, dynamic>?;
    final raw = account?['last_synced_at'];
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  void start() {
    if (_started) return;
    _started = true;
    AuthService.loginListenable.addListener(_onAuthChanged);
    WidgetsBinding.instance.addObserver(this);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_onForeground()));
    unawaited(reload(auto: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onForeground());
    }
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn) {
      unawaited(reload(auto: true));
      return;
    }
    integrations = [];
    loading = false;
    error = null;
    healthJob = null;
    _importedByProvider.clear();
    _stopPolling();
    _health.stopWatching();
    notifyListeners();
  }

  Future<void> reload({bool silent = false, bool auto = false}) async {
    if (!AuthService.isLoggedIn) {
      integrations = [];
      loading = false;
      error = null;
      _stopPolling();
      notifyListeners();
      return;
    }
    if (!silent) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final data = await _api.getIntegrations();
      final list = (data['integrations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      integrations = list;
      loading = false;
      error = null;
      _syncPolling();
      _notifyMapIfRidesChanged(list);
      notifyListeners();
      if (auto) {
        unawaited(_autoRefresh());
      }
    } catch (e) {
      loading = false;
      if (!silent) error = e.toString();
      notifyListeners();
    }
  }

  Future<void> refreshServerChecks() async {
    if (!AuthService.isLoggedIn) return;
    try {
      await _api.refreshIntegrations();
      await reload(silent: true);
    } catch (_) {
      // Status poll still shows any jobs that did start.
    }
  }

  Future<void> startProviderSync(String provider, {String mode = 'delta'}) async {
    await _api.startSync(provider, mode: mode);
    await reload(silent: true);
  }

  Future<void> syncAppleHealth({bool full = false, bool force = true}) async {
    if (_healthBusy) return;
    final available = await _health.isAvailable();
    if (!available) {
      _setHealthJob(
        status: 'failed',
        message: 'Apple Health is available on iPhone',
      );
      notifyListeners();
      return;
    }
    _healthBusy = true;
    _setHealthJob(status: 'running', phase: 'reading', message: 'Reading Apple Health');
    notifyListeners();
    try {
      final after = full ? null : appleHealthLastSynced();
      final workouts = await _health.collectWorkouts(after: after);
      if (workouts.isEmpty) {
        _setHealthJob(
          status: 'completed',
          phase: 'done',
          message: full
              ? 'No cycling workouts found in Apple Health'
              : 'Up to date · last synced just now',
        );
        await reload(silent: true);
        return;
      }
      var imported = 0;
      var duplicates = 0;
      const batchSize = 20;
      for (var i = 0; i < workouts.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, workouts.length);
        _setHealthJob(
          status: 'running',
          phase: 'importing',
          message: 'Uploading $end of ${workouts.length} from Apple Health',
          imported: imported,
          discovered: workouts.length,
        );
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
        final batch = workouts.sublist(i, end);
        final result = await _api.ingestActivities([
          for (final workout in batch) workout.toJson(),
        ]);
        imported += (result['imported'] as num?)?.toInt() ?? 0;
        duplicates += (result['duplicates'] as num?)?.toInt() ?? 0;
      }
      _setHealthJob(
        status: 'completed',
        phase: 'done',
        message: imported == 0 && duplicates == 0
            ? 'Up to date · last synced just now'
            : 'Imported $imported · $duplicates duplicates merged',
        imported: imported,
        discovered: workouts.length,
      );
      RideMapRefresh.notify();
      await reload(silent: true);
    } catch (e) {
      _setHealthJob(status: 'failed', message: e.toString());
      rethrow;
    } finally {
      _healthBusy = false;
      _lastHealthAutoCheck = DateTime.now();
      notifyListeners();
    }
  }

  Future<void> _autoRefresh() async {
    if (!AuthService.isLoggedIn) return;
    await refreshServerChecks();
    if (appleHealthConnected) {
      unawaited(_health.startWatching(() => unawaited(_autoHealthCheck())));
      await _autoHealthCheck();
    }
  }

  Future<void> _onForeground() async {
    if (!AuthService.isLoggedIn) return;
    await refreshServerChecks();
    await _autoHealthCheck();
  }

  Future<void> _autoHealthCheck() async {
    if (!appleHealthConnected || _healthBusy) return;
    final last = _lastHealthAutoCheck;
    if (last != null && DateTime.now().difference(last) < _healthCooldown) {
      return;
    }
    try {
      await syncAppleHealth(full: appleHealthLastSynced() == null, force: false);
    } catch (_) {
      // Keep the last error on the Health card; do not block the app.
    }
  }

  void _syncPolling() {
    if (hasActiveJob) {
      _poll ??= Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(reload(silent: true)),
      );
    } else {
      _stopPolling();
    }
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  void _setHealthJob({
    required String status,
    String? phase,
    String? message,
    int imported = 0,
    int discovered = 0,
  }) {
    healthJob = {
      'provider': 'apple_health',
      'status': status,
      'mode': discovered > 0 ? 'delta' : 'check',
      'phase': phase,
      'message': message,
      'imported_count': imported,
      'discovered_count': discovered,
      'skipped_duplicate_count': 0,
    };
  }

  @override
  void dispose() {
    _stopPolling();
    _lifecycle?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _health.stopWatching();
    if (_started) {
      AuthService.loginListenable.removeListener(_onAuthChanged);
      _started = false;
    }
    super.dispose();
  }

  void _notifyMapIfRidesChanged(List<Map<String, dynamic>> list) {
    var merge = false;
    var full = false;
    for (final item in list) {
      final account = item['account'] as Map<String, dynamic>?;
      final provider = account?['provider'] as String?;
      if (provider == null) continue;
      final job = item['job'] as Map<String, dynamic>?;
      final imported = (job?['imported_count'] as num?)?.toInt() ?? 0;
      final status = job?['status'] as String?;
      final prev = _importedByProvider[provider];
      _importedByProvider[provider] = imported;
      if (prev == null) {
        if (_active.contains(status) && imported > 0) merge = true;
        continue;
      }
      if (imported <= prev) continue;
      if (_active.contains(status)) {
        merge = true;
      } else {
        full = true;
      }
    }
    if (full) {
      RideMapRefresh.notify();
    } else if (merge) {
      RideMapRefresh.notify(merge: true);
    }
  }
}
