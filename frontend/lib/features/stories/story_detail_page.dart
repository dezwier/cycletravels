import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../profiles/ride_stats.dart';
import '../rides/ride_list_tile.dart';
import '../rides/ride_stat_metric_card.dart';
import 'story_catalog_store.dart';
import 'story_edit_form.dart';
import 'story_hero_layout.dart';
import 'story_route_map.dart';

Map<String, dynamic> mergeStoryPayload(
  Map<String, dynamic>? current,
  Map<String, dynamic> incoming,
) {
  if (current == null) return Map<String, dynamic>.from(incoming);
  const keepIfIncomingNull = [
    'distance_m',
    'first_activity_at',
    'last_activity_at',
  ];
  return {
    ...current,
    ...incoming,
    for (final key in keepIfIncomingNull)
      if (incoming[key] == null && current[key] != null) key: current[key],
  };
}

Future<void> showStoryDrawer(
  BuildContext context, {
  required String storyId,
  Map<String, dynamic>? initialStoryData,
  VoidCallback? onDeleted,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (context) => StoryDetailPage(
      storyId: storyId,
      initialStoryData: initialStoryData,
      onDeleted: onDeleted,
    ),
  );
}

class StoryDetailPage extends StatefulWidget {
  final String storyId;
  final Map<String, dynamic>? initialStoryData;
  final VoidCallback? onDeleted; // Callback when story is deleted

  const StoryDetailPage({
    super.key,
    required this.storyId,
    this.initialStoryData,
    this.onDeleted,
  });

  @override
  State<StoryDetailPage> createState() => _StoryDetailPageState();
}

class _StoryDetailPageState extends State<StoryDetailPage> {
  static const _previewRideCount = 5;

  final ApiService _apiService = ApiService();
  final StoryCatalogStore _catalog = StoryCatalogStore.instance;
  bool _isDeleting = false;
  Map<String, dynamic>? _story;
  String? _errorMessage;
  RidePeriodStats _stats = RidePeriodStats.empty;
  final List<ActivityListItem> _rides = [];
  String? _ridesCursor;
  int _ridesTotal = 0;
  bool _ridesExpanded = false;
  bool _ridesLoading = false;
  bool _mapInteracting = false;
  final GlobalKey _mapCardKey = GlobalKey();
  final GlobalKey<StoryRouteMapState> _mapKey = GlobalKey<StoryRouteMapState>();

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_onCatalog);
    _seedFromCatalog();
    unawaited(_catalog.ensureStory(widget.storyId));
  }

  @override
  void dispose() {
    _catalog.removeListener(_onCatalog);
    super.dispose();
  }

  void _seedFromCatalog() {
    final cached =
        widget.initialStoryData ?? _catalog.story(widget.storyId);
    if (cached != null) {
      _story = mergeStoryPayload(_story, cached);
    }
    final stats = _catalog.stats(widget.storyId);
    if (stats != null) {
      _stats = RidePeriodStats.fromJson(stats);
    }
    final rides = _catalog.rides(widget.storyId);
    if (!_ridesExpanded && rides.items.isNotEmpty) {
      _rides
        ..clear()
        ..addAll(rides.items);
      _rides.sort(ActivityListItem.compareOldestFirst);
      _ridesCursor = rides.nextCursor;
      _ridesTotal = rides.total;
    }
  }

  void _onCatalog() {
    if (!mounted) return;
    setState(_seedFromCatalog);
  }

  Future<void> _loadStory() => _catalog.ensureStory(widget.storyId);

  void _applyStatsFromRides() {
    if (_rides.isEmpty) return;
    setState(() {
      _stats = RidePeriodStats.fromRides(
        _rides.map(
          (item) => (
            startedAt: item.ride.startedAt,
            distanceM: item.ride.distanceM,
            durationS: item.ride.durationS,
            elevationM: item.ride.elevationM,
          ),
        ),
      );
    });
  }

  Future<void> _loadRides({bool reset = true}) async {
    if (_ridesLoading) return;
    setState(() => _ridesLoading = true);
    try {
      final page = await _apiService.listStoryActivities(
        storyId: widget.storyId,
        limit: 30,
        cursor: reset ? null : _ridesCursor,
      );
      if (!mounted) return;
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ActivityListItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      setState(() {
        if (reset) {
          _rides
            ..clear()
            ..addAll(items);
        } else {
          _rides.addAll(items);
        }
        _rides.sort(ActivityListItem.compareOldestFirst);
        _ridesCursor = page['next_cursor'] as String?;
        _ridesTotal = (page['total'] as num?)?.toInt() ?? _rides.length;
        _ridesLoading = false;
      });
      if (_stats.trips == 0) _applyStatsFromRides();
    } catch (_) {
      if (mounted) setState(() => _ridesLoading = false);
    }
  }

  Future<void> _showMoreRides() async {
    setState(() => _ridesExpanded = true);
    while (_ridesCursor != null && mounted) {
      final before = _ridesCursor;
      await _loadRides(reset: false);
      if (_ridesCursor == before) break;
    }
  }

  Future<void> _focusRideOnMap(ActivityListItem item) async {
    final target = _mapCardKey.currentContext;
    if (target != null) {
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.02,
      );
    }
    if (!mounted) return;
    await _mapKey.currentState?.focusRide(
      rideId: item.ride.id,
      minLat: item.minLat,
      maxLat: item.maxLat,
      minLng: item.minLng,
      maxLng: item.maxLng,
      preview: item.preview,
    );
  }

  Future<void> _showEditStoryDialog() async {
    if (_story == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StoryEditForm(
        storyId: widget.storyId,
        story: _story!,
        onSaved: (updatedStory) {
          Navigator.of(context).pop();
          setState(() {
            _story = {..._story!, ...updatedStory};
          });
          _catalog.upsertStory(updatedStory);
          StoryCatalogRefresh.notify(storyId: widget.storyId, dropMap: true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Story updated successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error updating story: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteStory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Story'),
        content: const Text(
          'Are you sure you want to delete this story? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _isDeleting = true;
    });

    try {
      await _apiService.deleteStory(widget.storyId);
      await _catalog.removeStory(widget.storyId);
      StoryCatalogRefresh.notify();
      if (mounted) {
        Navigator.of(context).pop();
        widget.onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Story deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting story: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  bool _isCurrentUserAuthor() {
    if (!AuthService.isLoggedIn || _story == null) return false;
    final author = _story!['author'] as Map<String, dynamic>?;
    if (author == null) return false;
    final authorId = author['id'] as String?;
    return authorId != null && authorId == AuthService.userId;
  }

  String get _headerTitle {
    final title = (_story?['title'] as String?)?.trim();
    if (title == null || title.isEmpty) {
      return _story == null ? '' : 'Untitled';
    }
    return title;
  }

  String get _bannerSubtitle {
    final fromStory = _dateRangeLabel(
      firstRaw: _story?['first_activity_at'],
      lastRaw: _story?['last_activity_at'],
    );
    if (fromStory.isNotEmpty) return fromStory;
    DateTime? first;
    DateTime? last;
    for (final item in _rides) {
      final at = item.ride.startedAt;
      if (at == null) continue;
      if (first == null || at.isBefore(first)) first = at;
      if (last == null || at.isAfter(last)) last = at;
    }
    return _dateRangeLabel(firstRaw: first, lastRaw: last);
  }

  String _dateRangeLabel({Object? firstRaw, Object? lastRaw}) {
    DateTime? parseDate(Object? raw) {
      if (raw is DateTime) return raw;
      if (raw is String && raw.trim().isNotEmpty) {
        return DateTime.tryParse(raw.trim());
      }
      return null;
    }

    final first = parseDate(firstRaw);
    final last = parseDate(lastRaw);
    if (first == null && last == null) return '';
    final a = first ?? last!;
    final b = last ?? first!;
    final start = a.isBefore(b) ? a : b;
    final end = a.isBefore(b) ? b : a;
    if (start.year == end.year && start.month == end.month) {
      return DateFormat('MMM y').format(start);
    }
    if (start.year == end.year) {
      return '${DateFormat('MMM').format(start)} - ${DateFormat('MMM y').format(end)}';
    }
    return '${DateFormat('MMM y').format(start)} - ${DateFormat('MMM y').format(end)}';
  }

  String? get _imageUrl {
    final imageUrl = _story?['image_url'];
    if (imageUrl == null) return null;
    final urlStr = imageUrl.toString().trim();
    return urlStr.isEmpty ? null : urlStr;
  }

  bool get _hasStoryText {
    final summary = (_story?['summary'] as String?)?.trim() ?? '';
    final text = (_story?['text'] as String?)?.trim() ?? '';
    return summary.isNotEmpty || text.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.93,
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 36,
            child: ColoredBox(
              color: const Color(0x00000000),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _story != null
                ? _buildBody()
                : _errorMessage != null
                ? _buildError()
                : _catalog.storyFetched(widget.storyId)
                ? const Center(child: Text('Story not found'))
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            'Error loading story',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadStory, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[900]! : Colors.grey[100]!;
    final textColor = isDark ? Colors.white : Colors.black87;
    final textSecondaryColor = isDark ? Colors.white70 : Colors.black54;
    final imageUrl = _imageUrl;
    final visibleRides = _ridesExpanded
        ? _rides
        : _rides.take(_previewRideCount).toList();
    final canShowMore =
        !_ridesExpanded &&
        (_rides.length > _previewRideCount || _ridesTotal > _previewRideCount);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bannerHeight = StoryHeroLayout.bannerHeight(
          width: constraints.maxWidth,
          hasImage: true,
        );
        return RefreshIndicator(
          onRefresh: () async {
            await _catalog.ensureStory(widget.storyId);
          },
          child: CustomScrollView(
            physics: _mapInteracting
                ? const NeverScrollableScrollPhysics()
                : const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (_errorMessage != null && _story != null)
                SliverToBoxAdapter(child: _refreshWarning()),
              SliverToBoxAdapter(
                child: StoryBannerImage(
                  imageUrl: imageUrl,
                  height: bannerHeight,
                  title: _headerTitle,
                  subtitle: _bannerSubtitle,
                  showOwnerActions: _isCurrentUserAuthor(),
                  isDeleting: _isDeleting,
                  onEdit: _showEditStoryDialog,
                  onDelete: _deleteStory,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  StoryHeroLayout.cardEdgeInset,
                  16,
                  StoryHeroLayout.cardEdgeInset,
                  0,
                ),
                sliver: SliverToBoxAdapter(
                  child: RidePeriodStatsGrid(
                    period: _stats,
                    cardColor: cardColor,
                    textColor: textColor,
                    textSecondaryColor: textSecondaryColor,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  key: _mapCardKey,
                  padding: const EdgeInsets.fromLTRB(
                    StoryHeroLayout.cardEdgeInset,
                    16,
                    StoryHeroLayout.cardEdgeInset,
                    16,
                  ),
                  child: Card(
                    elevation: 2,
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: StoryRouteMap(
                      key: _mapKey,
                      storyId: widget.storyId,
                      routeColor: _story!['route_color'] as String?,
                      borderRadius: 0,
                      onInteracting: (active) {
                        if (_mapInteracting == active) return;
                        setState(() => _mapInteracting = active);
                      },
                    ),
                  ),
                ),
              ),
              if (visibleRides.isNotEmpty)
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final item = visibleRides[index];
                    return RideListTile(
                      item: item,
                      index: index + 1,
                      showStory: false,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      cardColor: cardColor,
                      textColor: textColor,
                      textSecondaryColor: textSecondaryColor,
                      onView: () => _focusRideOnMap(item),
                    );
                  }, childCount: visibleRides.length),
                ),
              if (canShowMore)
                SliverToBoxAdapter(
                  child: Center(
                    child: TextButton(
                      onPressed: _ridesLoading ? null : _showMoreRides,
                      child: Text(_ridesLoading ? 'Loading…' : 'Show more'),
                    ),
                  ),
                ),
              if (_hasStoryText)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
                  sliver: SliverToBoxAdapter(child: _buildText()),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _refreshWarning() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.orange.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange[700],
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(fontSize: 14, color: Colors.orange[700]),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              setState(() {
                _errorMessage = null;
              });
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            color: Colors.orange[700],
          ),
        ],
      ),
    );
  }

  Widget _buildText() {
    final summary = (_story!['summary'] as String?)?.trim() ?? '';
    final text = (_story!['text'] as String?)?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.darkGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppTheme.darkGreen.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Text(
              summary,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                height: 1.5,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (text.isNotEmpty)
          MarkdownBody(
            data: text,
            styleSheet: MarkdownStyleSheet(
              p: TextStyle(
                fontSize: 16,
                height: 1.7,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h1: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h1Padding: const EdgeInsets.only(top: 32, bottom: 0),
              h2: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h2Padding: const EdgeInsets.only(top: 12, bottom: 0),
              h3: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              h3Padding: const EdgeInsets.only(top: 12, bottom: 0),
              strong: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              em: TextStyle(
                fontStyle: FontStyle.italic,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              code: TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[800]
                    : Colors.grey[200],
              ),
              codeblockDecoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.grey[800]
                    : Colors.grey[200],
                borderRadius: BorderRadius.circular(4),
              ),
              blockquote: TextStyle(
                fontStyle: FontStyle.italic,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
              blockquoteDecoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: AppTheme.darkGreen, width: 4),
                ),
              ),
              listBullet: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
              ),
              listBulletPadding: const EdgeInsets.only(
                top: 9,
                bottom: 0,
                left: 0,
              ),
              horizontalRuleDecoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
