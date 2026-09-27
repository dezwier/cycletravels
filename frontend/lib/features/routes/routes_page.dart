import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';
import '../rides/ride_list_tile.dart';
import '../rides/ride_selection.dart';
import '../rides/rides_page.dart';
import '../stories/story_catalog_store.dart';
import '../stories/story_detail_page.dart';
import '../stories/story_picker_sheet.dart';

class RoutesPage extends StatefulWidget {
  const RoutesPage({
    super.key,
    this.onStartBuilder,
    this.onOpenTravels,
    this.onSelectionCountChanged,
  });

  final VoidCallback? onStartBuilder;
  final VoidCallback? onOpenTravels;
  final ValueChanged<int>? onSelectionCountChanged;

  @override
  State<RoutesPage> createState() => RoutesPageState();
}

class RoutesPageState extends State<RoutesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingRoutes = true;
  List<ActivityListItem> _routes = [];
  String? _errorMessage;
  final RideSelection _selection = RideSelection();
  bool _selecting = false;

  int get selectedCount => _selection.selectedCount(_routes.length);

  @override
  void initState() {
    super.initState();
    AuthService.loginListenable.addListener(_onAuthChanged);
    _loadRoutes();
  }

  @override
  void dispose() {
    AuthService.loginListenable.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() => _loadRoutes();

  void _notifySelection() {
    widget.onSelectionCountChanged?.call(selectedCount);
    if (mounted) setState(() {});
  }

  void _toggleSelect(String id) {
    _selection.toggle(id);
    if (_selection.selectAllMatchingFilter &&
        _selection.selectedCount(_routes.length) <= 0) {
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

  Future<void> addToPlannedTravel() async {
    if (selectedCount <= 0) return;
    final assigned = await StoryPickerSheet.show(
      context,
      kind: StoryKind.planned,
    );
    if (assigned == null || !mounted) return;
    try {
      final payload = _selection.toAssignPayload(filters: const {});
      if (payload['activity_ids'] is List) {
        payload['route_ids'] = payload.remove('activity_ids');
      }
      final result = await _apiService.assignRoutes(
        storyId: assigned,
        payload: payload,
      );
      final count = (result['assigned'] as num?)?.toInt() ?? selectedCount;
      _selection.clear();
      _selecting = false;
      _notifySelection();
      StoryCatalogRefresh.notify(storyId: assigned, dropMap: true);
      _toast(
        'Added $count ${count == 1 ? 'route' : 'routes'} to planned travel',
      );
      await _loadRoutes();
    } catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> _loadRoutes() async {
    if (!AuthService.isLoggedIn) {
      setState(() {
        _routes = [];
        _isLoadingRoutes = false;
        _errorMessage = null;
      });
      return;
    }
    setState(() {
      _isLoadingRoutes = true;
      _errorMessage = null;
    });
    try {
      final routes = await _apiService.getAllRoutes();
      final items = [
        for (final json in routes) ActivityListItem.fromJson(json),
      ];
      items.sort((a, b) => -ActivityListItem.compareOldestFirst(a, b));
      setState(() {
        _routes = items;
        _isLoadingRoutes = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoadingRoutes = false;
      });
    }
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
      final result = await _apiService.uploadRouteGpx(File(path));
      final imported = result['imported'] ?? 0;
      final failed = result['failed'] ?? 0;
      _toast(
        failed == 0
            ? 'Imported $imported ${imported == 1 ? 'route' : 'routes'}'
            : 'Imported $imported · $failed failed',
      );
      await _loadRoutes();
    } catch (e) {
      _toast(e.toString());
    }
  }

  void create() {
    if (!mounted) return;
    if (!AuthService.isLoggedIn) {
      AppBanner.show(context, 'Please log in to create a route');
      return;
    }
    widget.onStartBuilder?.call();
  }

  Future<void> reload() => _loadRoutes();

  void _toast(String message) {
    if (!mounted) return;
    AppBanner.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = ShellOverlayPanel.contentBottomInset(context);
    if (!AuthService.isLoggedIn) {
      return _Message(bottom: bottom, text: 'Log in to see your routes.');
    }
    if (_errorMessage != null && _routes.isEmpty) {
      return _Message(bottom: bottom, text: _errorMessage!);
    }
    if (_routes.isEmpty && !_isLoadingRoutes) {
      return Column(
        children: [
          _countHeader(title: '0 routes', canSelect: false),
          Expanded(
            child: _Message(
              bottom: bottom,
              text: 'No routes yet. Tap New to draw one on the map.',
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _loadRoutes,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 12, 0, bottom),
        itemCount: _routes.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            final count = selectedCount;
            final title = count > 0
                ? (count == 1 ? '1 selected' : '$count selected')
                : (_routes.length == 1
                      ? '1 route'
                      : '${_routes.length} routes');
            return _countHeader(title: title, canSelect: true);
          }
          final routeIndex = index - 1;
          final item = _routes[routeIndex];
          final previous = routeIndex > 0 ? _routes[routeIndex - 1] : null;
          final tile = RideListTile(
            item: item,
            selected: _selection.isSelected(item.ride.id),
            onToggleSelect: _selecting
                ? () => _toggleSelect(item.ride.id)
                : null,
            onView: () => TrackDetailRequest.show(item, isRoute: true),
            onStoryTap: item.ride.hasCollection
                ? () => StoryDetailRequest.show(
                    item.ride.storyId!,
                    kind: StoryKind.planned,
                  )
                : null,
          );
          if (!RideMonthSection.startsGroup(
            item.ride.startedAt,
            previous?.ride.startedAt,
          )) {
            return tile;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RideMonthDivider(
                startedAt: item.ride.startedAt,
                first: routeIndex == 0,
              ),
              tile,
            ],
          );
        },
      ),
    );
  }

  Widget _countHeader({required String title, required bool canSelect}) {
    final actionStyle = TextStyle(
      color: DetailScreenPalette.textSecondaryColor(context),
      fontSize: 13,
      fontWeight: FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: DetailScreenPalette.textColor(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (widget.onOpenTravels != null)
            GestureDetector(
              onTap: widget.onOpenTravels,
              child: Text('Travels', style: actionStyle),
            ),
          if (canSelect && _routes.isNotEmpty) ...[
            const SizedBox(width: 16),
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
                style: actionStyle,
              ),
            ),
          ],
        ],
      ),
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
