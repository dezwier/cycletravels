import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import 'ride_list_tile.dart';
import 'ride_selection.dart';
import 'rides_filter.dart';
import 'rides_filter_drawer.dart';
import 'rides_filter_store.dart';
import '../stories/story_detail_page.dart';
import '../stories/story_picker_sheet.dart';

class RidesPage extends StatefulWidget {
  const RidesPage({
    super.key,
    required this.onViewRide,
    this.onSelectionCountChanged,
  });

  final void Function(ActivityListItem item) onViewRide;
  final ValueChanged<int>? onSelectionCountChanged;

  @override
  State<RidesPage> createState() => RidesPageState();
}

class RidesPageState extends State<RidesPage> {
  final ActivityApiService _api = ActivityApiService();
  final ScrollController _scroll = ScrollController();
  final RidesFilterStore _filters = RidesFilterStore.instance;

  final List<ActivityListItem> _items = [];
  String? _nextCursor;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  Timer? _debounce;
  int _requestId = 0;
  int _appliedGeneration = -1;
  final RideSelection _selection = RideSelection();
  bool _selecting = false;

  RidesFilter get _filter => _filters.filter;

  int get selectedCount => _selection.selectedCount(_total);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    AuthService.loginListenable.addListener(_onAuthChanged);
    RideMapRefresh.tick.addListener(_onRidesChanged);
    _filters.addListener(_onFilterChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    AuthService.loginListenable.removeListener(_onAuthChanged);
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    _filters.removeListener(_onFilterChanged);
    super.dispose();
  }

  void openFilter() {
    unawaited(RidesFilterDrawer.show(context));
  }

  Future<void> addToStory() async {
    if (selectedCount <= 0) return;
    final assigned = await StoryPickerSheet.show(context);
    if (assigned == null || !mounted) return;
    try {
      final payload = _selection.toAssignPayload(
        filters: _filter.toAssignFilters(),
      );
      final result = await ApiService().assignActivities(
        storyId: assigned,
        payload: payload,
      );
      final count = (result['assigned'] as num?)?.toInt() ?? selectedCount;
      _selection.clear();
      _selecting = false;
      _notifySelection();
      RideMapRefresh.notify();
      _toast('Added $count ${count == 1 ? 'ride' : 'rides'} to story');
      await _reload(reset: true, silent: true);
    } catch (e) {
      _toast(e.toString());
    }
  }

  void _notifySelection() {
    widget.onSelectionCountChanged?.call(selectedCount);
    if (mounted) setState(() {});
  }

  void _toggleSelect(String id) {
    _selection.toggle(id);
    if (_selection.selectAllMatchingFilter &&
        _selection.selectedCount(_total) <= 0) {
      _selection.clear();
    }
    _notifySelection();
  }

  void _startSelecting() {
    setState(() => _selecting = true);
  }

  void _selectAllMatching() {
    _selection.selectAll();
    _selecting = true;
    _notifySelection();
  }

  void _clearSelection() {
    _selection.clear();
    _selecting = false;
    _notifySelection();
  }

  Future<void> upload() async {
    if (!AuthService.isLoggedIn) {
      _toast('Sign in to upload a GPX file');
      return;
    }
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['gpx', 'zip'],
        allowMultiple: false,
      );
      final path = picked?.files.single.path;
      if (path == null) return;
      final result = await _api.uploadGpx(File(path), provider: 'upload');
      final imported = result['imported'] ?? 0;
      final duplicates = result['duplicates'] ?? 0;
      _toast('Imported $imported · $duplicates duplicates skipped');
      RideMapRefresh.notify();
      await _reload(reset: true);
    } catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> sync() async {
    if (!AuthService.isLoggedIn) {
      _toast('Sign in to sync rides');
      return;
    }
    try {
      final data = await _api.getIntegrations();
      final list = (data['integrations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final started = <String>[];
      for (final item in list) {
        final account = item['account'] as Map<String, dynamic>? ?? {};
        final provider = '${account['provider'] ?? ''}';
        final connected = account['connected'] == true;
        final configured = account['configured'] != false;
        if ((provider == 'strava' || provider == 'komoot') &&
            connected &&
            configured) {
          await _api.startSync(provider);
          started.add(provider);
        }
      }
      if (started.isEmpty) {
        _toast('Connect Strava or Komoot in Settings first');
        return;
      }
      _toast('Sync started for ${started.join(' & ')}');
    } catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> _bootstrap() async {
    await _filters.ensureLoaded();
    await _reload(reset: true);
  }

  void _onAuthChanged() {
    unawaited(_filters.refreshFacets());
    _reload(reset: true);
  }

  void _onRidesChanged() {
    if (!AuthService.isLoggedIn) return;
    unawaited(_filters.refreshFacets());
    _reload(reset: true, silent: true);
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || _nextCursor == null) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 420) {
      _loadMore();
    }
  }

  void _onFilterChanged() {
    if (!mounted) return;
    setState(() {});
    if (_filters.generation == _appliedGeneration) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _reload(reset: true);
    });
  }

  Future<void> _reload({required bool reset, bool silent = false}) async {
    if (!AuthService.isLoggedIn) {
      if (!mounted) return;
      _selection.clear();
      _selecting = false;
      widget.onSelectionCountChanged?.call(0);
      setState(() {
        _items.clear();
        _nextCursor = null;
        _total = 0;
        _loading = false;
        _error = null;
      });
      return;
    }
    final id = ++_requestId;
    final generation = _filters.generation;
    final query = _filter.toQueryParameters();
    if (!silent) {
      setState(() {
        _loading = reset;
        _error = null;
        if (reset) {
          _items.clear();
          _nextCursor = null;
          _selection.clear();
          _selecting = false;
        }
      });
      if (reset) widget.onSelectionCountChanged?.call(0);
    }
    try {
      final page = await _api.listActivities(
        cursor: reset ? null : _nextCursor,
        filters: query,
      );
      if (!mounted || id != _requestId) return;
      _appliedGeneration = generation;
      if (reset) unawaited(_filters.refreshFacets());
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ActivityListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(items);
        } else {
          _items.addAll(items);
        }
        _nextCursor = page['next_cursor'] as String?;
        _total = (page['total'] as num?)?.toInt() ?? _items.length;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (_items.isEmpty) _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _nextCursor == null) return;
    setState(() => _loadingMore = true);
    await _reload(reset: false, silent: true);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = ShellOverlayPanel.contentBottomInset(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: !AuthService.isLoggedIn
          ? _SignedOut(bottom: bottom)
          : _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
          ? _Message(bottom: bottom, text: _error!)
          : _items.isEmpty
          ? _Message(
              bottom: bottom,
              text: _filter.hasActiveFilters
                  ? 'No rides match these filters'
                  : 'No rides yet. Upload a GPX or sync from Settings.',
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (_) => false,
              child: ListView.builder(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(0, 12, 0, bottom),
                itemCount: _items.length + 1 + (_loadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final count = selectedCount;
                    final title = count > 0
                        ? (count == 1 ? '1 selected' : '$count selected')
                        : (_total == 1 ? '1 ride' : '$_total rides');
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_items.isNotEmpty)
                            GestureDetector(
                              onTap: _selection.hasSelection
                                  ? _clearSelection
                                  : _selecting
                                  ? _selectAllMatching
                                  : _startSelecting,
                              child: Text(
                                _selection.hasSelection
                                    ? 'Clear'
                                    : _selecting
                                    ? 'Select all'
                                    : 'Select',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  final rideIndex = index - 1;
                  if (rideIndex >= _items.length) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    );
                  }
                  final item = _items[rideIndex];
                  return RideListTile(
                    item: item,
                    selected: _selection.isSelected(item.ride.id),
                    onToggleSelect: _selecting
                        ? () => _toggleSelect(item.ride.id)
                        : null,
                    onView: () => widget.onViewRide(item),
                    onStoryTap: item.ride.hasCollection
                        ? () => showStoryDrawer(
                              context,
                              storyId: item.ride.storyId!,
                            )
                        : null,
                  );
                },
              ),
            ),
    );
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut({required this.bottom});

  final double bottom;

  @override
  Widget build(BuildContext context) {
    return _Message(
      bottom: bottom,
      text: 'Sign in from your profile to see your rides.',
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.bottom, required this.text});

  final double bottom;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(24, 48, 24, bottom),
      children: [
        DecoratedBox(
          decoration: MapChromeDecorations.parchmentPanel(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MapChromeTheme.brownText,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
