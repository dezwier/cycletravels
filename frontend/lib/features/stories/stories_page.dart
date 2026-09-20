import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shell/shell_overlay_panel.dart';
import 'story_create_form.dart';
import 'story_overview_card.dart';

class StoriesPage extends StatefulWidget {
  const StoriesPage({super.key});

  @override
  State<StoriesPage> createState() => StoriesPageState();
}

class StoriesPageState extends State<StoriesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingStories = true;
  final List<Map<String, dynamic>> _stories = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadStories();
  }

  Future<void> _loadStories() async {
    setState(() {
      _isLoadingStories = true;
      _errorMessage = null;
    });

    try {
      final items = await _apiService.getAllStories();
      if (!mounted) return;
      setState(() {
        _stories
          ..clear()
          ..addAll(items);
        _isLoadingStories = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoadingStories = false;
      });
    }
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final previous = List<Map<String, dynamic>>.from(_stories);
    setState(() {
      _stories
        ..clear()
        ..addAll(reorderItems(previous, oldIndex, newIndex));
    });
    try {
      await _apiService.reorderStories(
        _stories.map((story) => story['id'] as String).toList(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stories
          ..clear()
          ..addAll(previous);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save story order: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _isLoadingStories && _stories.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : _errorMessage != null && _stories.isEmpty
        ? Center(
            child: Card(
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
                      'Error loading stories',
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
        : _stories.isEmpty
        ? Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.book, size: 80, color: AppTheme.darkGreen),
                    SizedBox(height: 16),
                    Text(
                      'Travel Stories',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text('Read inspiring travel blogposts'),
                    SizedBox(height: 16),
                    Text(
                      'No stories yet',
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
      16,
      16,
      ShellOverlayPanel.contentBottomInset(context),
    );
  }

  Widget _storyTile(int index, {required bool reorderable}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: StoryOverviewCard(
        story: _stories[index],
        onDeleted: _loadStories,
        cardColor: isDark ? Colors.grey[900]! : Colors.grey[100]!,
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to create a story')),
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
        onSaved: () {
          Navigator.of(context).pop();
          _loadStories();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Story created successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error creating story: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    ).whenComplete(() {
      FocusManager.instance.primaryFocus?.unfocus();
    });
  }
}
