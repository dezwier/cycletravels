import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/widgets/guide_card.dart';
import '../../shared/widgets/media_card_shell.dart';
import '../../shell/shell_overlay_panel.dart';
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
    return Stack(
      fit: StackFit.expand,
      children: [
        _isLoadingGuides
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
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
                          'Error loading guides',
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
                          onPressed: _loadGuides,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : _guides.isEmpty
            ? Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.explore,
                          size: 80,
                          color: AppTheme.darkGreen,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Tips & Guides',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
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
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadGuides,
                child: GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    12,
                    12,
                    ShellOverlayPanel.contentBottomInset(context),
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 4,
                    mainAxisSpacing: 4,
                    childAspectRatio: MediaCardShell.catalogAspectRatio,
                  ),
                  itemCount: _guides.length,
                  itemBuilder: (context, index) {
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return GuideCard(
                      guide: _guides[index],
                      onDeleted: _loadGuides,
                      cardColor: isDark ? Colors.grey[900]! : Colors.grey[100]!,
                    );
                  },
                ),
              ),
        Positioned(
          right: 16,
          bottom: ShellOverlayPanel.bottomChromeHeight(context) + 16,
          child: FloatingActionButton.small(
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
        ),
      ],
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
