import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';

class RideImportSection extends StatefulWidget {
  const RideImportSection({super.key});

  @override
  State<RideImportSection> createState() => _RideImportSectionState();
}

class _RideImportSectionState extends State<RideImportSection> {
  final _api = ActivityApiService();
  List<Map<String, dynamic>> _integrations = [];
  bool _loading = true;
  String? _error;
  String? _busyProvider;
  Timer? _poll;
  Timer? _tick;

  static const _active = {'pending', 'running', 'cancelling'};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  bool get _hasActiveJob => _integrations.any((item) {
    final job = item['job'] as Map<String, dynamic>?;
    return job != null && _active.contains(job['status']);
  });

  void _syncPolling() {
    final shouldPoll = _hasActiveJob;
    if (shouldPoll && _poll == null) {
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _reload(silent: true));
    } else if (!shouldPoll && _poll != null) {
      _poll?.cancel();
      _poll = null;
    }
    if (shouldPoll && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!shouldPoll && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  Future<void> _reload({bool silent = false}) async {
    if (!AuthService.isLoggedIn) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _api.getIntegrations();
      final list = (data['integrations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _integrations = list;
        _loading = false;
        _error = null;
      });
      _syncPolling();
      final completed = list.any((item) {
        final job = item['job'] as Map<String, dynamic>?;
        return job != null && job['status'] == 'completed';
      });
      if (completed) RideMapRefresh.notify();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = e.toString();
      });
    }
  }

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
      if (e.toString().contains('CANCELED') || e.toString().contains('cancel')) {
        return;
      }
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _sync(String provider) async {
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
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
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
      default:
        return provider;
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text('Sign in to import rides from Strava, Komoot, or GPX files.'),
      );
    }
    if (AuthService.accessToken == null || AuthService.accessToken!.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text('Sign out and sign in again to enable ride import.'),
      );
    }
    if (_loading && _integrations.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (_error != null && _integrations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          children: [
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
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
          onSync: () => _sync('strava'),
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
          onSync: () => _sync('komoot'),
          onPause: () => _pause('komoot'),
          onDisconnect: () => _disconnect('komoot'),
          onUpload: () => _upload(provider: 'komoot'),
          onDelete: () => _deleteImported('komoot'),
          connectHint: 'API access pending — upload GPX exports instead',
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
    final active = status == 'pending' || status == 'running' || status == 'cancelling';
    final explain = _JobExplain.from(
      platform: title,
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
                  child: Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                ),
                if (busy)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Text(
                    explain.headline,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                    ),
                  ),
              ],
            ),
            if (!uploadOnly && !connected && !configured && connectHint != null)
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
            if (explain.showPanel) ...[
              const SizedBox(height: 8),
              if (explain.showBar)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LinearProgressIndicator(
                    value: explain.progress,
                    color: AppTheme.darkGreen,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              _StatusPanel(explain: explain),
            ],
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 0,
              children: [
                if (!uploadOnly && !connected && configured && onConnect != null)
                  _chip('Connect', onConnect, enabled: !busy),
                if (!uploadOnly && !connected && !configured && onUpload != null)
                  _chip('Upload GPX', onUpload, enabled: !busy),
                if (!uploadOnly && connected && !active && onSync != null)
                  _chip(status == 'cancelled' || status == 'failed' ? 'Resume' : 'Sync now', onSync, enabled: !busy),
                if (active && onPause != null)
                  _chip('Pause', onPause, enabled: !busy),
                if (onUpload != null && (uploadOnly || connected))
                  _chip('Upload GPX', onUpload, enabled: !busy),
                if (!uploadOnly && connected && !active && onDisconnect != null)
                  _chip('Disconnect', onDisconnect, enabled: !busy),
                if (rides > 0 && onDelete != null && !active)
                  _chip('Delete imported rides', onDelete, enabled: !busy, danger: true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, VoidCallback? onPressed, {bool enabled = true, bool danger = false}) {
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

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.explain});

  final _JobExplain explain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.75),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(explain.what, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(explain.why, style: muted),
          const SizedBox(height: 4),
          Text(
            explain.wait,
            style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _JobExplain {
  const _JobExplain({
    required this.headline,
    required this.what,
    required this.why,
    required this.wait,
    required this.showPanel,
    required this.showBar,
    this.progress,
  });

  final String headline;
  final String what;
  final String why;
  final String wait;
  final bool showPanel;
  final bool showBar;
  final double? progress;

  static _JobExplain from({
    required String platform,
    required bool connected,
    required int rides,
    required bool uploadOnly,
    required Map<String, dynamic>? job,
  }) {
    if (uploadOnly && job == null) {
      return _JobExplain(
        headline: rides == 0 ? 'None yet' : '$rides rides',
        what: '',
        why: '',
        wait: '',
        showPanel: false,
        showBar: false,
      );
    }
    if (job == null) {
      return _JobExplain(
        headline: connected ? (rides == 0 ? 'Not synced' : '$rides rides') : 'Not connected',
        what: '',
        why: '',
        wait: '',
        showPanel: false,
        showBar: false,
      );
    }

    final status = job['status'] as String?;
    final phase = job['phase'] as String?;
    final imported = (job['imported_count'] as num?)?.toInt() ?? 0;
    final discovered = (job['discovered_count'] as num?)?.toInt() ?? 0;
    final skipped = (job['skipped_duplicate_count'] as num?)?.toInt() ?? 0;
    final failed = (job['failed_count'] as num?)?.toInt() ?? 0;
    final remaining = (job['remaining_count'] as num?)?.toInt();
    final until = _parseTime(job['rate_limited_until']);
    final now = DateTime.now();
    final rateLimited = until != null && until.isAfter(now);
    final kind = job['rate_limit_kind'] as String? ??
        ((until != null && until.toUtc().hour == 0 && until.toUtc().minute <= 1) ? 'daily' : 'short');
    final listing = phase == 'discover' ||
        (status == 'running' && imported == 0 && (remaining == null || remaining == 0) && skipped > 0);
    final barValue = discovered > 0 ? ((imported + skipped) / discovered).clamp(0.0, 1.0) : null;

    if (status == 'cancelling') {
      return _JobExplain(
        headline: 'Pausing',
        what: 'Stopping after the current ride. $imported new this run, $rides already on the map.',
        why: 'Pause keeps everything already imported. Nothing is deleted.',
        wait: 'A few seconds.',
        showPanel: true,
        showBar: true,
        progress: barValue,
      );
    }

    if (rateLimited) {
      final daily = kind == 'daily';
      return _JobExplain(
        headline: daily ? 'Daily Strava limit' : 'Waiting on Strava',
        what: daily
            ? 'Strava returned 429 Too Many Requests — the daily cap is used up. $imported new this run are saved, $rides on the map.'
            : 'Strava returned 429 Too Many Requests — the 15-minute cap is used up. $imported new this run are saved, $rides on the map.',
        why: daily
            ? 'The daily limit resets at midnight UTC. Requests that hit the 15-minute cap still count toward this daily total.'
            : 'The 15-minute limit resets at :00, :15, :30 and :45 past the hour. Those extra requests still count toward the daily cap.',
        wait: '${_waitUntil(until)} You can leave this screen.',
        showPanel: true,
        showBar: true,
        progress: barValue,
      );
    }

    if (status == 'pending') {
      final afterLimit = until != null && !rateLimited;
      return _JobExplain(
        headline: afterLimit ? 'Resuming' : 'Starting',
        what: afterLimit
            ? 'Strava delay ended. $imported new this run, $rides on the map.'
            : 'Sync is queued.',
        why: 'A background importer picks this up. Already imported rides stay on the map.',
        wait: afterLimit
            ? 'Should continue within 10 seconds. If this sits here, the importer may be restarting.'
            : 'Usually starts within 10 seconds. Keep the app open or come back later.',
        showPanel: true,
        showBar: true,
        progress: barValue,
      );
    }

    if (status == 'running' && listing) {
      return _JobExplain(
        headline: 'Reading $platform',
        what: 'Walking your $platform library. $skipped already in Cycle Travels are skipped.',
        why: 'We list activities first, then download GPS. Skipping does not delete anything.',
        wait: 'Usually 1–2 minutes for ~1,500 activities. The card stays like this until listing finishes — that is normal.',
        showPanel: true,
        showBar: true,
      );
    }

    if (status == 'running') {
      final left = remaining ?? 0;
      return _JobExplain(
        headline: 'Downloading',
        what: left > 0
            ? 'Imported $imported this run · $left still to download · $rides already on the map.'
            : 'Imported $imported this run · wrapping up · $rides on the map.',
        why: 'Each ride needs a GPS download from $platform. Indoor rides without GPS are skipped.',
        wait: left > 0
            ? 'Strava pauses at :00, :15, :30 and :45, and the daily cap at midnight UTC. A large library often takes several hours. Pauses are automatic; you can leave.'
            : 'Under a minute.',
        showPanel: true,
        showBar: true,
        progress: barValue,
      );
    }

    if (status == 'cancelled') {
      return _JobExplain(
        headline: 'Paused',
        what: 'Stopped on purpose. $imported new this run, $rides total saved.',
        why: 'Pause does not delete imported rides.',
        wait: 'Tap Resume whenever you want. It continues from here; you do not start over.',
        showPanel: true,
        showBar: false,
      );
    }

    if (status == 'failed') {
      final err = (job['error_message'] as String?)?.trim() ?? '';
      final hit429 = err.contains('429') || err.toLowerCase().contains('rate limit');
      return _JobExplain(
        headline: hit429 ? 'Waiting on Strava' : 'Stopped',
        what: hit429
            ? 'Strava returned 429 Too Many Requests. $imported new this run are saved, $rides on the map.'
            : (err.isNotEmpty ? err : 'The importer hit an error.'),
        why: hit429
            ? 'The 15-minute limit resets at :00, :15, :30 and :45; the daily limit resets at midnight UTC.'
            : 'Rides already saved are kept ($rides on the map).',
        wait: hit429
            ? 'Tap Resume after the next :00/:15/:30/:45, or after midnight UTC if the daily cap was hit.'
            : 'Tap Resume to try again.',
        showPanel: true,
        showBar: false,
      );
    }

    if (status == 'completed') {
      final onlySkipped = imported == 0 && skipped > 0;
      return _JobExplain(
        headline: '$rides rides',
        what: onlySkipped
            ? 'Last sync finished without new downloads. It confirmed $skipped rides you already have. $rides on the map.'
            : 'Last sync finished. $imported new · $skipped already imported · $failed without GPS. $rides on the map.',
        why: onlySkipped
            ? 'If $platform still has older rides, tap Sync now. A short run like this means the importer only saw rides already saved.'
            : 'New $platform rides later? Tap Sync now. A full library can take a few hours because of $platform’s download cap.',
        wait: 'Nothing to wait for unless you tap Sync now.',
        showPanel: true,
        showBar: false,
      );
    }

    return _JobExplain(
      headline: rides == 0 ? 'None yet' : '$rides rides',
      what: '',
      why: '',
      wait: '',
      showPanel: false,
      showBar: false,
    );
  }

  static String _waitUntil(DateTime at) {
    final remaining = at.difference(DateTime.now());
    final clock = _clock(at);
    if (remaining.inHours >= 2) {
      final hours = remaining.inHours;
      final mins = remaining.inMinutes.remainder(60);
      return 'Resumes automatically at $clock local (${hours}h ${mins}m left).';
    }
    if (remaining.inMinutes >= 1) {
      return 'Resumes automatically at $clock (in ${remaining.inMinutes} min).';
    }
    if (remaining.inSeconds > 0) {
      return 'Resumes automatically at $clock (under a minute).';
    }
    return 'Resumes automatically now.';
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
