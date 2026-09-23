import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../health/apple_health_collector.dart';
import '../rides/ride_sync_watcher.dart';

class RideImportSection extends StatefulWidget {
  const RideImportSection({super.key, this.healthCollector});

  final AppleHealthCollector? healthCollector;

  @override
  State<RideImportSection> createState() => _RideImportSectionState();
}

class _RideImportSectionState extends State<RideImportSection> {
  final _api = ActivityApiService();
  final RideSyncWatcher _sync = RideSyncWatcher.instance;
  late final AppleHealthCollector _health =
      widget.healthCollector ?? HealthKitAppleHealthCollector();
  String? _busyProvider;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sync.addListener(_onSync);
    _sync.start();
    unawaited(_sync.reload());
    _syncPollingClock();
  }

  @override
  void dispose() {
    _sync.removeListener(_onSync);
    _tick?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> get _integrations => _sync.integrations;
  bool get _loading => _sync.loading;
  String? get _error => _sync.error;
  bool get _hasActiveJob => _sync.hasActiveJob;

  void _onSync() {
    if (!mounted) return;
    setState(() {});
    _syncPollingClock();
  }

  void _syncPollingClock() {
    if (_hasActiveJob && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!_hasActiveJob && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  Future<void> _reload({bool silent = false}) => _sync.reload(silent: silent);

  Map<String, dynamic>? _item(String provider) {
    for (final item in _integrations) {
      final account = item['account'] as Map<String, dynamic>?;
      if (account?['provider'] == provider) return item;
    }
    return null;
  }

  Future<void> _connect(String provider) async {
    setState(() => _busyProvider = provider);
    try {
      final url = await _api.authorizeUrl(provider);
      if (url == null || url.isEmpty) {
        _toast('Connect is unavailable until API access is configured.');
        return;
      }
      final result = await FlutterWebAuth2.authenticate(
        url: url,
        callbackUrlScheme: 'cycletravels',
      );
      final ok = Uri.parse(result).queryParameters['ok'] == '1';
      if (!ok) {
        _toast('Could not connect $provider');
        return;
      }
      _toast('$provider connected');
      await _reload();
    } catch (e) {
      if (e.toString().contains('CANCELED') ||
          e.toString().contains('cancel')) {
        return;
      }
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _connectAppleHealth() async {
    setState(() => _busyProvider = 'apple_health');
    try {
      final available = await _health.isAvailable();
      if (!available) {
        _toast('Apple Health is available on iPhone.');
        return;
      }
      final granted = await _health.requestAccess();
      if (!granted) {
        _toast('Apple Health access was not granted.');
        return;
      }
      await _api.connectAppleHealth();
      _toast('Apple Health connected');
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _syncAppleHealth() async {
    setState(() => _busyProvider = 'apple_health');
    try {
      final workouts = await _health.collectWorkouts();
      if (workouts.isEmpty) {
        _toast('No cycling workouts found in Apple Health.');
        await _reload();
        return;
      }
      var imported = 0;
      var duplicates = 0;
      const batchSize = 20;
      for (var i = 0; i < workouts.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, workouts.length);
        final batch = workouts.sublist(i, end);
        final result = await _api.ingestActivities([
          for (final workout in batch) workout.toJson(),
        ]);
        imported += (result['imported'] as num?)?.toInt() ?? 0;
        duplicates += (result['duplicates'] as num?)?.toInt() ?? 0;
      }
      _toast('Imported $imported · $duplicates duplicates merged');
      RideMapRefresh.notify();
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _startProviderSync(String provider) async {
    setState(() => _busyProvider = provider);
    try {
      await _api.startSync(provider);
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _pause(String provider) async {
    setState(() => _busyProvider = provider);
    try {
      await _api.cancelSync(provider);
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _disconnect(String provider) async {
    setState(() => _busyProvider = provider);
    try {
      await _api.disconnect(provider);
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _upload({required String provider}) async {
    setState(() => _busyProvider = provider);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['gpx', 'zip'],
        allowMultiple: false,
      );
      final path = picked?.files.single.path;
      if (path == null) return;
      final result = await _api.uploadGpx(File(path), provider: provider);
      final imported = result['imported'] ?? 0;
      final duplicates = result['duplicates'] ?? 0;
      _toast('Imported $imported · $duplicates duplicates skipped');
      RideMapRefresh.notify();
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _deleteImported(String provider) async {
    final label = _platformLabel(provider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $label rides?'),
        content: Text(
          'This permanently deletes imported $label rides from Cycle Travels. '
          'Rides from other platforms are left alone. GPX files cannot be recovered.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyProvider = provider);
    try {
      final deleted = await _api.deleteActivities(provider: provider);
      _toast('Deleted $deleted $label rides');
      RideMapRefresh.notify();
      await _reload();
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  static String _platformLabel(String provider) {
    switch (provider) {
      case 'strava':
        return 'Strava';
      case 'komoot':
        return 'Komoot';
      case 'upload':
        return 'uploaded';
      case 'apple_health':
        return 'Apple Health';
      default:
        return provider;
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    AppBanner.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text(
          'Sign in to import rides from Strava, Komoot, Apple Health, or GPX files.',
        ),
      );
    }
    if (AuthService.accessToken == null || AuthService.accessToken!.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text('Sign out and sign in again to enable ride import.'),
      );
    }
    if (_loading && _integrations.isEmpty) {
      return const SizedBox(height: 8);
    }
    if (_error != null && _integrations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          children: [
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(onPressed: _reload, child: const Text('Retry')),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PlatformCard(
          title: 'Strava',
          icon: Icons.directions_bike,
          item: _item('strava'),
          busy: _busyProvider == 'strava',
          onConnect: () => _connect('strava'),
          onSync: () => _startProviderSync('strava'),
          onPause: () => _pause('strava'),
          onDisconnect: () => _disconnect('strava'),
          onUpload: () => _upload(provider: 'strava'),
          onDelete: () => _deleteImported('strava'),
        ),
        _PlatformCard(
          title: 'Komoot',
          icon: Icons.terrain,
          item: _item('komoot'),
          busy: _busyProvider == 'komoot',
          onConnect: () => _connect('komoot'),
          onSync: () => _startProviderSync('komoot'),
          onPause: () => _pause('komoot'),
          onDisconnect: () => _disconnect('komoot'),
          onUpload: () => _upload(provider: 'komoot'),
          onDelete: () => _deleteImported('komoot'),
          connectHint: 'Upload for now',
        ),
        _PlatformCard(
          title: 'Apple Health',
          icon: Icons.favorite_outline,
          item: _item('apple_health'),
          busy: _busyProvider == 'apple_health',
          connectHint: appleHealthSupported ? null : 'Available on iPhone',
          onConnect: () => _connectAppleHealth(),
          onSync: () => _syncAppleHealth(),
          onPause: null,
          onDisconnect: () => _disconnect('apple_health'),
          onUpload: null,
          onDelete: () => _deleteImported('apple_health'),
        ),
        _PlatformCard(
          title: 'Other files',
          icon: Icons.upload_file,
          item: _item('upload'),
          busy: _busyProvider == 'upload',
          uploadOnly: true,
          onConnect: null,
          onSync: null,
          onPause: null,
          onDisconnect: null,
          onUpload: () => _upload(provider: 'upload'),
          onDelete: () => _deleteImported('upload'),
        ),
      ],
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
    required this.title,
    required this.icon,
    required this.item,
    required this.busy,
    this.uploadOnly = false,
    this.connectHint,
    this.onConnect,
    this.onSync,
    this.onPause,
    this.onDisconnect,
    this.onUpload,
    this.onDelete,
  });

  final String title;
  final IconData icon;
  final Map<String, dynamic>? item;
  final bool busy;
  final bool uploadOnly;
  final String? connectHint;
  final VoidCallback? onConnect;
  final VoidCallback? onSync;
  final VoidCallback? onPause;
  final VoidCallback? onDisconnect;
  final VoidCallback? onUpload;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final account = item?['account'] as Map<String, dynamic>? ?? {};
    final job = item?['job'] as Map<String, dynamic>?;
    final connected = account['connected'] == true;
    final configured = account['configured'] != false;
    final rides = (account['ride_count'] as num?)?.toInt() ?? 0;
    final status = job?['status'] as String?;
    final active =
        status == 'pending' || status == 'running' || status == 'cancelling';
    final explain = _JobExplain.from(
      connected: connected,
      rides: rides,
      uploadOnly: uploadOnly,
      job: job,
    );

    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: AppTheme.darkGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  explain.headline,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ],
            ),
            if (!connected && connectHint != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(connectHint!, style: theme.textTheme.bodySmall),
              ),
            if (connected && account['display_name'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Connected as ${account['display_name']}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (explain.line != null) ...[
              const SizedBox(height: 8),
              if (explain.showBar)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: LinearProgressIndicator(
                    value: explain.progress,
                    color: AppTheme.darkGreen,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              Text(explain.line!, style: theme.textTheme.bodySmall),
            ] else if (explain.showBar) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: explain.progress,
                color: AppTheme.darkGreen,
                minHeight: 5,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 0,
              children: [
                if (!uploadOnly &&
                    !connected &&
                    configured &&
                    onConnect != null)
                  _chip('Connect', onConnect, enabled: !busy),
                if (!uploadOnly &&
                    !connected &&
                    !configured &&
                    onUpload != null)
                  _chip('Upload', onUpload, enabled: !busy),
                if (!uploadOnly && connected && !active && onSync != null)
                  _chip('Sync', onSync, enabled: !busy),
                if (active && onPause != null)
                  _chip('Pause', onPause, enabled: !busy),
                if (onUpload != null && (uploadOnly || connected))
                  _chip('Upload', onUpload, enabled: !busy),
                if (!uploadOnly && connected && !active && onDisconnect != null)
                  _chip('Disconnect', onDisconnect, enabled: !busy),
                if (rides > 0 && onDelete != null && !active)
                  _chip('Delete rides', onDelete, enabled: !busy, danger: true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
    String label,
    VoidCallback? onPressed, {
    bool enabled = true,
    bool danger = false,
  }) {
    return TextButton(
      onPressed: enabled ? onPressed : null,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        foregroundColor: danger ? Colors.red.shade700 : AppTheme.darkGreen,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label),
    );
  }
}

class _JobExplain {
  const _JobExplain({
    required this.headline,
    this.line,
    this.showBar = false,
    this.progress,
  });

  final String headline;
  final String? line;
  final bool showBar;
  final double? progress;

  static _JobExplain from({
    required bool connected,
    required int rides,
    required bool uploadOnly,
    required Map<String, dynamic>? job,
  }) {
    final idle = _JobExplain(
      headline: !connected && !uploadOnly
          ? 'Not connected'
          : (rides == 0 ? 'None yet' : '$rides rides'),
    );
    if (job == null) return idle;

    final status = job['status'] as String?;
    final imported = (job['imported_count'] as num?)?.toInt() ?? 0;
    final discovered = (job['discovered_count'] as num?)?.toInt() ?? 0;
    final skipped = (job['skipped_duplicate_count'] as num?)?.toInt() ?? 0;
    final remaining = (job['remaining_count'] as num?)?.toInt();
    final until = _parseTime(job['rate_limited_until']);
    final rateLimited = until != null && until.isAfter(DateTime.now());
    final kind = job['rate_limit_kind'] as String?;
    final barValue = discovered > 0
        ? ((imported + skipped) / discovered).clamp(0.0, 1.0)
        : null;

    if (status == 'cancelling') {
      return const _JobExplain(headline: 'Pausing', showBar: true);
    }
    if (rateLimited) {
      final clock = _clock(until);
      final daily = kind == 'daily';
      return _JobExplain(
        headline: 'Waiting',
        line: daily
            ? 'Strava daily limit · resumes $clock'
            : 'Strava 15-min limit · resumes $clock',
        showBar: true,
        progress: barValue,
      );
    }
    if (status == 'pending' || status == 'running') {
      return _JobExplain(
        headline: 'Syncing',
        line: remaining != null && remaining > 0 ? '$remaining left' : null,
        showBar: true,
        progress: barValue,
      );
    }
    if (status == 'cancelled') {
      return const _JobExplain(headline: 'Paused');
    }
    if (status == 'failed') {
      final err = (job['error_message'] as String?)?.trim() ?? '';
      final hit429 =
          err.contains('429') || err.toLowerCase().contains('rate limit');
      return _JobExplain(
        headline: hit429 ? 'Waiting' : 'Failed',
        line: hit429
            ? 'Strava rate limit'
            : (err.isEmpty ? 'Sync failed' : err),
      );
    }
    return idle;
  }

  static DateTime? _parseTime(dynamic iso) {
    if (iso is! String || iso.isEmpty) return null;
    try {
      return DateTime.parse(iso).toLocal();
    } catch (_) {
      return null;
    }
  }

  static String _clock(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}
