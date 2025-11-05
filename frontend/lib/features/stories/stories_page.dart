import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/story_card.dart';
import 'story_create_form.dart';

class StoriesPage extends StatefulWidget {
  const StoriesPage({super.key});

  @override
  State<StoriesPage> createState() => _StoriesPageState();
}

class _StoriesPageState extends State<StoriesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingStories = true;
  List<Map<String, dynamic>> _stories = [];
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
      final stories = await _apiService.getAllStories();
      setState(() {
        _stories = stories;
        _isLoadingStories = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoadingStories = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoadingStories
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 64, color: Colors.red),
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
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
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
                )
              : _stories.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.book, size: 80, color: AppTheme.darkGreen),
                          SizedBox(height: 16),
                          Text(
                            'Travel Stories',
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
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
                    )
                  : RefreshIndicator(
                      onRefresh: _loadStories,
                      child: GridView.builder(
                        padding: const EdgeInsets.all(16.0),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.1,
                        ),
                        itemCount: _stories.length,
                        itemBuilder: (context, index) {
                          final story = _stories[index];
                          return StoryCard(
                            story: story,
                            onDeleted: _loadStories,
                            margin: EdgeInsets.zero,
                          );
                        },
                      ),
                    ),
      floatingActionButton: FloatingActionButton.small(
        onPressed: () {
          if (!AuthService.isLoggedIn) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please log in to create a story'),
              ),
            );
            return;
          }
          _showAddStoryDialog(context);
        },
        backgroundColor: AppTheme.darkGreen,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  void _showAddStoryDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StoryCreateForm(
        onSaved: () {
          Navigator.of(context).pop();
          _loadStories(); // Refresh the list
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
    );
  }
}
