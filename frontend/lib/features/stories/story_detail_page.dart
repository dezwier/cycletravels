import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import 'story_edit_form.dart';
import 'story_route_map.dart';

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
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  bool _isDeleting = false;
  Map<String, dynamic>? _story;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Use initial data if available, otherwise fetch
    if (widget.initialStoryData != null) {
      _story = widget.initialStoryData;
      _isLoading = false;
      // Still fetch full story in background to get complete data
      _loadStory();
    } else {
      _loadStory();
    }
  }

  Future<void> _loadStory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final story = await _apiService.getStory(widget.storyId);
      setState(() {
        _story = story;
        _isLoading = false;
        _errorMessage = null; // Clear any previous errors
      });
    } catch (e) {
      setState(() {
        // Only set error if we don't have initial data to fall back to
        if (_story == null) {
          _errorMessage = e.toString();
        } else {
          // If we have initial data, show a warning but don't block the UI
          _errorMessage = 'Failed to refresh story data: ${e.toString()}';
        }
        _isLoading = false;
      });
    }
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
            // Merge updated story data, preserving existing fields that might not be in response
            _story = {
              ..._story!,
              ...updatedStory,
            };
          });
          _loadStory(); // Reload to get complete updated data including image_url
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
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Story'),
        content: const Text('Are you sure you want to delete this story? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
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
      if (mounted) {
        Navigator.of(context).pop(); // Close the bottom sheet
        widget.onDeleted?.call(); // Notify parent to refresh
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
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Story',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : Colors.black87,
                    ),
                  ),
                ),
                if (_isCurrentUserAuthor() && !_isDeleting)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _showEditStoryDialog,
                    tooltip: 'Edit story',
                  ),
                if (_isCurrentUserAuthor() && !_isDeleting)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: _deleteStory,
                    tooltip: 'Delete story',
                  ),
                if (_isDeleting)
                  const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Content
          Expanded(
            child: _isLoading && _story == null
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null && _story == null
                    ? Center(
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
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _loadStory,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _story == null
                        ? const Center(
                            child: Text('Story not found'),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadStory,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(22.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Error banner if refresh failed but we have data
                                  if (_errorMessage != null && _story != null) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                      margin: const EdgeInsets.only(bottom: 16),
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
                                          Icon(Icons.warning_amber_rounded, color: Colors.orange[700], size: 20),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              _errorMessage!,
                                              style: TextStyle(
                                                fontSize: 14,
                                                color: Colors.orange[700],
                                              ),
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
                                    ),
                                  ],
                                  // Title and Author in a Row
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _story!['title'] as String? ?? 'Untitled',
                                          style: TextStyle(
                                            fontSize: 32,
                                            fontWeight: FontWeight.bold,
                                            height: 1.2,
                                            color: Theme.of(context).brightness == Brightness.dark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                      ),
                                      if (_story!['author'] != null) ...[
                                        const SizedBox(width: 16),
                                        _buildAuthorInfoCompact(_story!['author'] as Map<String, dynamic>),
                                      ],
                                    ],
                                  ),
                                  // Time updated
                                  if (_story!['time_updated'] != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      _formatTimeUpdated(_story!['time_updated'] as String?),
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                  // Image below title (always show, placeholder if null)
                                  const SizedBox(height: 16),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: _buildStoryImage(_story!['image_url']),
                                  ),
                                  const SizedBox(height: 12),
                                  StoryRouteMap(
                                    storyId: widget.storyId,
                                    routeColor: _story!['route_color'] as String?,
                                  ),
                                  const SizedBox(height: 22),
                                  // Summary with better styling
                                  if (_story!['summary'] != null &&
                                      (_story!['summary'] as String).isNotEmpty) ...[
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
                                        _story!['summary'] as String,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          height: 1.5,
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.9),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  // Full text with markdown rendering
                                  if (_story!['text'] != null &&
                                      (_story!['text'] as String).isNotEmpty) ...[
                                    MarkdownBody(
                                      data: _story!['text'] as String,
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
                                        h3Padding: const EdgeInsets.only(top: 9, bottom: 0),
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
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                                        ),
                                        blockquoteDecoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color: AppTheme.darkGreen,
                                              width: 4,
                                            ),
                                          ),
                                        ),
                                        listBullet: TextStyle(
                                          color: Theme.of(context).colorScheme.onSurface,
                                        ),
                                        listBulletPadding: const EdgeInsets.only(top: 9, bottom: 0, left: 0),
                                        horizontalRuleDecoration: BoxDecoration(
                                          border: Border(
                                            top: BorderSide(
                                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.2),
                                              width: 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ] else if (_story!['summary'] == null ||
                                      (_story!['summary'] as String).isEmpty) ...[
                                    Center(
                                      child: Text(
                                        'No content available',
                                        style: TextStyle(
                                          fontSize: 16,
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  String _formatTimeUpdated(String? timeUpdated) {
    if (timeUpdated == null) return '';
    try {
      final dateTime = DateTime.parse(timeUpdated);
      return DateFormat('MMM d, y').format(dateTime);
    } catch (e) {
      return timeUpdated;
    }
  }

  Widget _buildStoryImage(dynamic imageUrl) {
    // Handle both String? and dynamic types, normalize to string
    String? imageUrlString;
    if (imageUrl == null) {
      imageUrlString = null;
    } else {
      final urlStr = imageUrl.toString().trim();
      imageUrlString = urlStr.isEmpty ? null : urlStr;
    }
    
    // Only show placeholder if imageUrl is null or empty/whitespace
    if (imageUrlString == null) {
      return _buildImagePlaceholder(context);
    }
    
    // Show image if we have a valid URL
    return Image.network(
      imageUrlString,
      width: double.infinity,
      fit: BoxFit.cover,
      headers: const {
        'Accept': 'image/*',
      },
      errorBuilder: (context, error, stackTrace) {
        return _buildImagePlaceholder(context);
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _buildImageLoadingPlaceholder(context);
      },
    );
  }

  Widget _buildImagePlaceholder(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.image,
        size: 50,
        color: isDark ? Colors.grey[600]! : Colors.grey[500]!,
      ),
    );
  }

  Widget _buildImageLoadingPlaceholder(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: CircularProgressIndicator(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget _buildAuthorInfoCompact(Map<String, dynamic> author) {
    final authorName = author['name'] ?? 'Unknown Author';
    final authorImageUrl = author['image_url'] as String?;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (authorImageUrl != null)
          CircleAvatar(
            radius: 16,
            backgroundImage: NetworkImage(authorImageUrl),
            onBackgroundImageError: (_, __) {},
          )
        else
          CircleAvatar(
            radius: 16,
            backgroundColor: AppTheme.darkGreen.withValues(alpha: 0.2),
            child: Icon(
              Icons.person,
              color: AppTheme.darkGreen,
              size: 16,
            ),
          ),
        const SizedBox(width: 8),
        Text(
          authorName,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}

