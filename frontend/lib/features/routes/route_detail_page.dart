import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import 'route_create_form.dart';

class RouteDetailPage extends StatefulWidget {
  final String routeId;
  final Map<String, dynamic>? initialRouteData;
  final VoidCallback? onDeleted;

  const RouteDetailPage({
    super.key,
    required this.routeId,
    this.initialRouteData,
    this.onDeleted,
  });

  @override
  State<RouteDetailPage> createState() => _RouteDetailPageState();
}

class _RouteDetailPageState extends State<RouteDetailPage> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  bool _isDeleting = false;
  Map<String, dynamic>? _route;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialRouteData != null) {
      _route = widget.initialRouteData;
      _isLoading = false;
      _loadRoute();
    } else {
      _loadRoute();
    }
  }

  Future<void> _loadRoute() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final route = await _apiService.getRoute(widget.routeId);
      setState(() {
        _route = route;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      setState(() {
        if (_route == null) {
          _errorMessage = e.toString();
        } else {
          _errorMessage = 'Failed to refresh route data: ${e.toString()}';
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _showEditRouteDialog() async {
    if (_route == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => RouteEditForm(
        routeId: widget.routeId,
        route: _route!,
        onSaved: (updatedRoute) {
          Navigator.of(context).pop();
          setState(() {
            _route = updatedRoute;
          });
          _loadRoute();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Route updated successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error updating route: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteRoute() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Route'),
        content: const Text('Are you sure you want to delete this route? This action cannot be undone.'),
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
      await _apiService.deleteRoute(widget.routeId);
      if (mounted) {
        Navigator.of(context).pop();
        widget.onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Route deleted successfully'),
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
            content: Text('Error deleting route: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  bool _isCurrentUserAuthor() {
    if (!AuthService.isLoggedIn || _route == null) return false;
    final author = _route!['author'] as Map<String, dynamic>?;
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
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Route',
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
                    onPressed: _showEditRouteDialog,
                    tooltip: 'Edit route',
                  ),
                if (_isCurrentUserAuthor() && !_isDeleting)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: _deleteRoute,
                    tooltip: 'Delete route',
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
          Expanded(
            child: _isLoading && _route == null
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null && _route == null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline, size: 64, color: Colors.red),
                            const SizedBox(height: 16),
                            Text(
                              'Error loading route',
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
                              onPressed: _loadRoute,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _route == null
                        ? const Center(
                            child: Text('Route not found'),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadRoute,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(22.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (_errorMessage != null && _route != null) ...[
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
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _route!['title'] as String? ?? 'Untitled',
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
                                      if (_route!['author'] != null) ...[
                                        const SizedBox(width: 16),
                                        _buildAuthorInfoCompact(_route!['author'] as Map<String, dynamic>),
                                      ],
                                    ],
                                  ),
                                  if (_route!['subtitle'] != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      _route!['subtitle'] as String,
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                  if (_route!['time_updated'] != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      _formatTimeUpdated(_route!['time_updated'] as String?),
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                  // Route metadata
                                  if (_route!['length'] != null || 
                                      _route!['elevation'] != null || 
                                      _route!['difficulty'] != null ||
                                      _route!['country'] != null ||
                                      _route!['category'] != null) ...[
                                    const SizedBox(height: 16),
                                    _buildRouteMetadata(),
                                  ],
                                  const SizedBox(height: 16),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: _buildRouteImage(_route!['image_url']),
                                  ),
                                  const SizedBox(height: 22),
                                  if (_route!['summary'] != null &&
                                      (_route!['summary'] as String).isNotEmpty) ...[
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
                                        _route!['summary'] as String,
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
                                  if (_route!['intro'] != null &&
                                      (_route!['intro'] as String).isNotEmpty) ...[
                                    Text(
                                      _route!['intro'] as String,
                                      style: TextStyle(
                                        fontSize: 16,
                                        height: 1.7,
                                        color: Theme.of(context).colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  if (_route!['text'] != null &&
                                      (_route!['text'] as String).isNotEmpty) ...[
                                    MarkdownBody(
                                      data: _route!['text'] as String,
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
                                  ] else if (_route!['summary'] == null ||
                                      (_route!['summary'] as String).isEmpty) ...[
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

  Widget _buildRouteMetadata() {
    final length = _route!['length'] as double?;
    final elevation = _route!['elevation'] as double?;
    final difficulty = _route!['difficulty'] as String?;
    final country = _route!['country'] as String?;
    final category = _route!['category'] as String?;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.grey[800]!.withValues(alpha: 0.5)
            : Colors.grey[100]!,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [
          if (length != null)
            _buildMetadataChip(Icons.straighten, '${length.toStringAsFixed(1)} km'),
          if (elevation != null)
            _buildMetadataChip(Icons.trending_up, '${elevation.toStringAsFixed(0)} m'),
          if (difficulty != null)
            _buildMetadataChip(Icons.speed, difficulty),
          if (country != null)
            _buildMetadataChip(Icons.flag, country),
          if (category != null)
            _buildMetadataChip(Icons.category, category),
        ],
      ),
    );
  }

  Widget _buildMetadataChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppTheme.darkGreen),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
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

  Widget _buildRouteImage(dynamic imageUrl) {
    String? imageUrlString;
    if (imageUrl == null) {
      imageUrlString = null;
    } else {
      final urlStr = imageUrl.toString().trim();
      imageUrlString = urlStr.isEmpty ? null : urlStr;
    }
    
    if (imageUrlString == null) {
      return _buildImagePlaceholder(context);
    }
    
    return Image.network(
      imageUrlString,
      width: double.infinity,
      fit: BoxFit.cover,
      headers: const {
        'Accept': 'image/*',
      },
      errorBuilder: (context, error, stackTrace) {
        debugPrint('Image load error for URL: $imageUrlString - $error');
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
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.route,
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
        borderRadius: BorderRadius.circular(12),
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

