import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';

/// Polls provider sync jobs and bumps [RideMapRefresh] as new rides arrive.
///
/// Started from the app shell so Rides chrome Sync still updates the map
/// even when Settings is closed.
class RideSyncWatcher extends ChangeNotifier {
  RideSyncWatcher({ActivityApiService? api})
    : _api = api ?? ActivityApiService();

  static RideSyncWatcher? _instance;
  static RideSyncWatcher get instance => _instance ??= RideSyncWatcher();
  static set instance(RideSyncWatcher value) => _instance = value;

  static const _active = {'pending', 'running', 'cancelling'};

  final ActivityApiService _api;
  final Map<String, int> _importedByProvider = {};
  Timer? _poll;
  bool _started = false;

  List<Map<String, dynamic>> integrations = [];
  bool loading = true;
  String? error;

  bool get hasActiveJob => integrations.any((item) {
    final job = item['job'] as Map<String, dynamic>?;
    return job != null && _active.contains(job['status']);
  });

  void start() {
    if (_started) return;
    _started = true;
    AuthService.loginListenable.addListener(_onAuthChanged);
    unawaited(reload());
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn) {
      unawaited(reload());
      return;
    }
    integrations = [];
    loading = false;
    error = null;
    _importedByProvider.clear();
    _stopPolling();
    notifyListeners();
  }

  Future<void> reload({bool silent = false}) async {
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
    } catch (e) {
      loading = false;
      if (!silent) error = e.toString();
      notifyListeners();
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

  @override
  void dispose() {
    _stopPolling();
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
