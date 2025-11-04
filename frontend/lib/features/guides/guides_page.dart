import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import 'guide_detail_page.dart';
import 'guide_create_form.dart';

class GuidesPage extends StatefulWidget {
  const GuidesPage({super.key});

  @override
  State<GuidesPage> createState() => _GuidesPageState();
}

class _GuidesPageState extends State<GuidesPage> {
  final ApiService _apiService = ApiService();
  bool _isLoadingGuides = true;
  List<Map<String, dynamic>> _guides = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadGuides();
  }

  Future<void> _loadGuides() async {
    setState(() {
      _isLoadingGuides = true;
      _errorMessage = null;
    });

    try {
      final guides = await _apiService.getAllGuides();
      setState(() {
        _guides = guides;
        _isLoadingGuides = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoadingGuides = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoadingGuides
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(
                        'Error loading guides',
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
                        onPressed: _loadGuides,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _guides.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.explore, size: 80, color: AppTheme.darkGreen),
                          SizedBox(height: 16),
                          Text(
                            'Tips & Guides',
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 8),
                          Text('Learn about bikepacking and cycling'),
                          SizedBox(height: 16),
                          Text(
                            'No guides yet',
                            style: TextStyle(fontSize: 16, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadGuides,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16.0),
                        itemCount: _guides.length,
                        itemBuilder: (context, index) {
                          final guide = _guides[index];
                          return _GuideCard(
                            guide: guide,
                            onDeleted: _loadGuides,
                          );
                        },
                      ),
                    ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          if (!AuthService.isLoggedIn) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please log in to create a guide'),
              ),
            );
            return;
          }
          _showAddGuideDialog(context);
        },
        backgroundColor: AppTheme.darkGreen,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  void _showAddGuideDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => GuideCreateForm(
        onSaved: () {
          Navigator.of(context).pop();
          _loadGuides(); // Refresh the list
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Guide created successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error creating guide: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  final Map<String, dynamic> guide;
  final VoidCallback? onDeleted;

  const _GuideCard({
    required this.guide,
    this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final author = guide['author'] as Map<String, dynamic>?;
    final authorName = author?['name'] ?? 'Unknown Author';
    final authorImageUrl = author?['image_url'] as String?;
    final title = guide['title'] as String? ?? 'Untitled';
    final summary = guide['summary'] as String?;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
      ),
      child: InkWell(
        onTap: () {
          final guideId = guide['id'] as String?;
          if (guideId != null) {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (context) => GuideDetailPage(
                guideId: guideId,
                initialGuideData: guide,
                onDeleted: onDeleted,
              ),
            );
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (authorImageUrl != null)
                        CircleAvatar(
                          radius: 12,
                          backgroundImage: NetworkImage(authorImageUrl),
                          onBackgroundImageError: (_, __) {},
                        )
                      else
                        const CircleAvatar(
                          radius: 12,
                          child: Icon(Icons.person, size: 14),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        authorName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (summary != null && summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
