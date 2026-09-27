import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shell/shell_overlay_panel.dart';
import 'story_catalog_store.dart';
import 'story_create_form.dart';
import 'story_overview_card.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shared/widgets/app_card.dart';

class StoriesPage extends StatefulWidget {
  const StoriesPage({
    super.key,
    this.kind = StoryKind.travel,
    this.bottomInset,
    this.topInset = 16,
    this.compactEmpty = false,
  });

  final String kind;
  final double? bottomInset;
  final double topInset;
  final bool compactEmpty;

  bool get planned => kind == StoryKind.planned;

  @override
  State<StoriesPage> createState() => StoriesPageState();
}

class StoriesPageState extends State<StoriesPage> {
  final ApiService _apiService = ApiService();
  late StoryCatalogStore _catalog = StoryCatalogStore.forKind(widget.kind);
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_onCatalog);
    unawaited(_catalog.hydrate());
  }

  @override
  void didUpdateWidget(StoriesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind == widget.kind) return;
    _catalog.removeListener(_onCatalog);
    _catalog = StoryCatalogStore.forKind(widget.kind);
    _catalog.addListener(_onCatalog);
    setState(() => _errorMessage = _catalog.listError);
    unawaited(_catalog.refreshList());
  }

  @override
  void dispose() {
    _catalog.removeListener(_onCatalog);
    super.dispose();
  }

  List<Map<String, dynamic>> get _stories => [
    for (final story in _catalog.stories)
      if ('${story['kind'] ?? StoryKind.travel}' == widget.kind) story,
  ];

  void _onCatalog() {
    if (!mounted) return;
    setState(() => _errorMessage = _catalog.listError);
  }

  Future<void> _loadStories() => _catalog.refreshList();

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final previous = List<Map<String, dynamic>>.from(_stories);
    _catalog.setList(reorderItems(previous, oldIndex, newIndex));
    try {
      await _apiService.reorderStories(
        _stories.map((story) => story['id'] as String).toList(),
      );
    } catch (e) {
      if (!mounted) return;
      _catalog.setList(previous);
      AppBanner.show(context, 'Could not save travel order: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return _errorMessage != null && _stories.isEmpty
        ? Center(
            child: AppCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 64,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.planned
                          ? 'Error loading planned travels'
                          : 'Error loading travels',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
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
                    ElevatedButton(
                      onPressed: _loadStories,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          )
        : _stories.isEmpty && _catalog.listFetched
        ? widget.compactEmpty
        ? Center(
            child: Text(
              widget.planned ? 'No planned travels yet' : 'No travels yet',
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurface.withValues(
                  alpha: 0.6,
                ),
              ),
            ),
          )
        : Center(
            child: AppCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.book, size: 80, color: AppTheme.darkGreen),
                    SizedBox(height: 16),
                    Text(
                      widget.planned ? 'Planned travels' : 'Travels',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      widget.planned
                          ? 'Group routes you have not ridden yet'
                          : 'Read inspiring travel blogposts',
                    ),
                    SizedBox(height: 16),
                    Text(
                      widget.planned
                          ? 'No planned travels yet'
                          : 'No travels yet',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          )
        : ValueListenableBuilder<bool>(
            valueListenable: AuthService.loginListenable,
            builder: (context, loggedIn, _) {
              return RefreshIndicator(
                onRefresh: _loadStories,
                child: loggedIn ? _reorderableList() : _plainList(),
              );
            },
          );
  }

  EdgeInsets _listPadding(BuildContext context) {
    return EdgeInsets.fromLTRB(
      16,
      widget.topInset,
      16,
      widget.bottomInset ?? ShellOverlayPanel.contentBottomInset(context),
    );
  }

  Widget _storyTile(int index, {required bool reorderable}) {
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: StoryOverviewCard(
        story: _stories[index],
        onDeleted: _loadStories,
        cardColor: AppTheme.cardFill(context),
      ),
    );
    if (!reorderable) return card;
    return ReorderableDelayedDragStartListener(
      key: ValueKey(_stories[index]['id']),
      index: index,
      child: card,
    );
  }

  Widget _plainList() {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: _listPadding(context),
      itemCount: _stories.length,
      itemBuilder: (context, index) => _storyTile(index, reorderable: false),
    );
  }

  Widget _reorderableList() {
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: _listPadding(context),
      itemCount: _stories.length,
      onReorder: _onReorder,
      proxyDecorator: (child, index, animation) {
        return Material(
          elevation: 6,
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: child,
        );
      },
      itemBuilder: (context, index) => _storyTile(index, reorderable: true),
    );
  }

  void create() {
    if (!mounted) return;
    if (!AuthService.isLoggedIn) {
      AppBanner.show(
        context,
        widget.planned
            ? 'Please log in to create a planned travel'
            : 'Please log in to create a travel',
      );
      return;
    }
    _showAddStoryDialog(context);
  }

  void _showAddStoryDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StoryCreateForm(
        planned: widget.planned,
        onSaved: () {
          Navigator.of(context).pop();
          _loadStories();
          AppBanner.show(
            context,
            widget.planned
                ? 'Planned travel created successfully!'
                : 'Travel created successfully!',
          );
        },
        onError: (error) {
          AppBanner.show(
            context,
            widget.planned
                ? 'Error creating planned travel: $error'
                : 'Error creating travel: $error',
          );
        },
      ),
    ).whenComplete(() {
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }
}
