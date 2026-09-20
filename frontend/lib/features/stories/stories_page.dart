import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/media_card_shell.dart';
import '../../shared/widgets/story_card.dart';
import '../../shell/shell_overlay_panel.dart';
import 'story_create_form.dart';

class StoriesPage extends StatefulWidget {
  const StoriesPage({super.key});

  @override
  State<StoriesPage> createState() => StoriesPageState();
}

class StoriesPageState extends State<StoriesPage> {
  final ApiService _apiService = ApiService();
  final ScrollController _scroll = ScrollController();
  bool _isLoadingStories = true;
  bool _loadingMore = false;
  final List<Map<String, dynamic>> _stories = [];
  String? _nextCursor;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadStories(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || _nextCursor == null) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 420) {
      _loadStories(reset: false);
    }
  }

  Future<void> _loadStories({bool reset = true}) async {
    if (!reset && (_loadingMore || _nextCursor == null)) return;
    setState(() {
      if (reset) {
        _isLoadingStories = true;
        _errorMessage = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final page = await _apiService.listStories(
        cursor: reset ? null : _nextCursor,
      );
      final items = (page['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        if (reset) {
          _stories
            ..clear()
            ..addAll(items);
        } else {
          _stories.addAll(items);
        }
        _nextCursor = page['next_cursor'] as String?;
        _isLoadingStories = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoadingStories = false;
        _loadingMore = false;
      });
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
                          onPressed: () => _loadStories(reset: true),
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
            : RefreshIndicator(
                onRefresh: () => _loadStories(reset: true),
                child: GridView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    ShellOverlayPanel.contentBottomInset(context),
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: MediaCardShell.catalogAspectRatio,
                  ),
                  itemCount: _stories.length + (_loadingMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= _stories.length) {
                      return const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return StoryCard(
                      story: _stories[index],
                      onDeleted: () => _loadStories(reset: true),
                      cardColor: isDark ? Colors.grey[900]! : Colors.grey[100]!,
                    );
                  },
                ),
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
          _loadStories(reset: true);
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
