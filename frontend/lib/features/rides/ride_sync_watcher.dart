import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import '../health/apple_health_collector.dart';
import '../health/apple_health_payload.dart';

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
  final Map<String, String?> _jobIdByProvider = {};
  final Map<String, int> _rideCountByProvider = {};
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
    _jobIdByProvider.clear();
    _rideCountByProvider.clear();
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
      // 401 handling logs the user out; don't flash the raw API error.
      if (!AuthService.isLoggedIn) {
        integrations = [];
        error = null;
      } else if (!silent) {
        error = e.toString().replaceFirst('Exception: ', '');
      }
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

  Future<void> syncAppleHealth({bool full = false}) async {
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
      var imported = 0;
      var duplicates = 0;
      var queued = 0;
      var uploaded = 0;
      await for (final workout in _health.streamWorkouts(after: after)) {
        uploaded++;
        _setHealthJob(
          status: 'running',
          phase: 'importing',
          message: 'Uploading $uploaded from Apple Health',
          imported: imported,
          discovered: uploaded,
        );
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
        final payload = await _uploadPayload(workout);
        final result = await _api.ingestActivities([payload]);
        final accepted = (result['accepted'] as num?)?.toInt();
        if (accepted == null) {
          imported += (result['imported'] as num?)?.toInt() ?? 0;
          duplicates += (result['duplicates'] as num?)?.toInt() ?? 0;
        } else {
          queued += accepted;
        }
      }
      if (uploaded == 0) {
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
      if (queued > 0) {
        await _waitForServerImport();
      } else {
        _setHealthJob(
          status: 'completed',
          phase: 'done',
          message: imported == 0 && duplicates == 0
              ? 'Up to date · last synced just now'
              : 'Imported $imported · $duplicates duplicates merged',
          imported: imported,
          discovered: uploaded,
        );
        RideMapRefresh.notify();
        await reload(silent: true);
      }
    } catch (e) {
      _setHealthJob(status: 'failed', message: e.toString());
    } finally {
      _healthBusy = false;
      _lastHealthAutoCheck = DateTime.now();
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> _uploadPayload(AppleHealthWorkoutDraft workout) {
    final json = workout.toJson();
    final points = (json['points'] as List?)?.length ?? 0;
    final heart = (json['hr_samples'] as List?)?.length ?? 0;
    final power = (json['power_samples'] as List?)?.length ?? 0;
    if (points + heart + power < 200) {
      return Future.value(prepareWorkoutUpload(json));
    }
    return compute(prepareWorkoutUpload, json);
  }

  Map<String, dynamic>? _serverHealthJob() {
    for (final item in integrations) {
      final account = item['account'] as Map<String, dynamic>?;
      if (account?['provider'] == 'apple_health') {
        final job = item['job'];
        if (job is Map<String, dynamic>) return job;
        if (job is Map) return Map<String, dynamic>.from(job);
      }
    }
    return null;
  }

  Future<void> _waitForServerImport() async {
    for (var attempt = 0; attempt < 60; attempt++) {
      await reload(silent: true);
      final job = _serverHealthJob();
      final status = job?['status'] as String?;
      if (job != null) {
        _setHealthJob(
          status: status ?? 'running',
          phase: job['phase'] as String?,
          message: job['message'] as String? ?? 'Importing from Apple Health',
          imported: (job['imported_count'] as num?)?.toInt() ?? 0,
          discovered: (job['discovered_count'] as num?)?.toInt() ?? 0,
        );
        notifyListeners();
      }
      if (status == 'completed' || status == 'failed' || status == 'cancelled') {
        RideMapRefresh.notify();
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    _setHealthJob(
      status: 'running',
      phase: 'importing',
      message: 'Apple Health import is still running',
    );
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
      await syncAppleHealth(full: appleHealthLastSynced() == null);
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
      final account = _asStringKeyMap(item['account']);
      final provider = account?['provider'] as String?;
      if (provider == null) continue;
      final job = _asStringKeyMap(item['job']);
      final jobId = job?['id']?.toString();
      final imported = (job?['imported_count'] as num?)?.toInt() ?? 0;
      final rideCount = (account?['ride_count'] as num?)?.toInt() ?? 0;
      final status = job?['status'] as String?;

      final prevJobId = _jobIdByProvider[provider];
      final prevImported = _importedByProvider[provider];
      final prevRideCount = _rideCountByProvider[provider];
      final sameJob =
          prevJobId != null && jobId != null && prevJobId == jobId;

      // imported_count resets per job — only compare within the same job id.
      final importedGrew =
          sameJob && prevImported != null && imported > prevImported;
      final rideCountGrew =
          prevRideCount != null && rideCount > prevRideCount;

      _jobIdByProvider[provider] = jobId;
      _importedByProvider[provider] = imported;
      _rideCountByProvider[provider] = rideCount;

      if (prevImported == null && prevRideCount == null) {
        // First observation for this provider this session.
        if (_active.contains(status) && imported > 0) merge = true;
        continue;
      }
      if (!importedGrew && !rideCountGrew) continue;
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

  static Map<String, dynamic>? _asStringKeyMap(Object? value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }
}
