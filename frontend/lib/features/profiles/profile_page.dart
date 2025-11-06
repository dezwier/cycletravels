import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/theme_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/widgets/guide_card.dart';
import '../../shared/widgets/story_card.dart';
import '../../shared/widgets/route_card.dart';
import 'sign_in_page.dart';
import 'profile_edit_form.dart';

class ProfilePage extends StatefulWidget {
  final ThemeService themeService;
  final VoidCallback? onAuthSuccess;

  const ProfilePage({
    super.key,
    required this.themeService,
    this.onAuthSuccess,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ApiService _apiService = ApiService();
  Map<String, dynamic>? _profileData;
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _userRoutes = [];
  bool _isLoadingRoutes = false;
  List<Map<String, dynamic>> _userStories = [];
  bool _isLoadingStories = false;
  List<Map<String, dynamic>> _userGuides = [];
  bool _isLoadingGuides = false;

  @override
  void initState() {
    super.initState();
    if (AuthService.isLoggedIn) {
      _loadProfile();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _loadProfile() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final profile = await _apiService.getProfile(AuthService.userId!);
      setState(() {
        _profileData = profile;
        _isLoading = false;
      });
      // Load routes, stories and guides after profile is loaded
      _loadUserRoutes();
      _loadUserStories();
      _loadUserGuides();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadUserRoutes() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }

    setState(() {
      _isLoadingRoutes = true;
    });

    try {
      final allRoutes = await _apiService.getAllRoutes();
      final userId = AuthService.userId!;
      
      // Filter routes by the current user's profile ID
      final userRoutes = allRoutes.where((route) {
        final author = route['author'] as Map<String, dynamic>?;
        final authorId = author?['id'] as String?;
        return authorId != null && authorId.toString() == userId;
      }).toList();

      setState(() {
        _userRoutes = userRoutes;
        _isLoadingRoutes = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingRoutes = false;
      });
      // Log error for debugging
      debugPrint('Error loading routes: $e');
    }
  }

  Future<void> _loadUserStories() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }

    setState(() {
      _isLoadingStories = true;
    });

    try {
      final allStories = await _apiService.getAllStories();
      final userId = AuthService.userId!;
      
      // Filter stories by the current user's profile ID
      final userStories = allStories.where((story) {
        final author = story['author'] as Map<String, dynamic>?;
        final authorId = author?['id'] as String?;
        return authorId != null && authorId.toString() == userId;
      }).toList();

      setState(() {
        _userStories = userStories;
        _isLoadingStories = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingStories = false;
      });
      // Silently fail - don't show error for stories
    }
  }

  Future<void> _loadUserGuides() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }

    setState(() {
      _isLoadingGuides = true;
    });

    try {
      final allGuides = await _apiService.getAllGuides();
      final userId = AuthService.userId!;
      
      // Filter guides by the current user's profile ID
      final userGuides = allGuides.where((guide) {
        final author = guide['author'] as Map<String, dynamic>?;
        final authorId = author?['id'] as String?;
        return authorId != null && authorId.toString() == userId;
      }).toList();

      setState(() {
        _userGuides = userGuides;
        _isLoadingGuides = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingGuides = false;
      });
      // Silently fail - don't show error for guides
    }
  }

  void _onAuthSuccess() {
    setState(() {});
    if (AuthService.isLoggedIn) {
      _loadProfile();
    }
    widget.onAuthSuccess?.call();
  }

  String _formatDate(String? dateString) {
    if (dateString == null) return 'N/A';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }

  String _formatNumber(dynamic value) {
    if (value == null) return '0';
    if (value is int) {
      return value.toString();
    }
    if (value is double) {
      return value.toStringAsFixed(1);
    }
    return value.toString();
  }

  Future<void> _showEditProfileDialog() async {
    if (_profileData == null || AuthService.userId == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ProfileEditForm(
        profileId: AuthService.userId!,
        profile: _profileData!,
        onSaved: (updatedProfile) {
          Navigator.of(context).pop();
          setState(() {
            _profileData = updatedProfile;
          });
          _loadProfile(); // Reload to get complete profile data
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile updated successfully!'),
              backgroundColor: Colors.green,
            ),
          );
        },
        onError: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error updating profile: $error'),
              backgroundColor: Colors.red,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return SignInPage(
        onAuthSuccess: _onAuthSuccess,
      );
    }

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppTheme.darkGreen,
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red[300],
            ),
            const SizedBox(height: 16),
            Text(
              'Error loading profile',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32.0),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadProfile,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.darkGreen,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (_profileData == null) {
      return const Center(
        child: Text('No profile data available'),
      );
    }

    final profile = _profileData!;
    final fullName = profile['full_name'] as String? ?? profile['user'] as String? ?? 'User';
    final username = profile['user'] as String?;
    final email = profile['email'] as String? ?? 'N/A';
    final bio = profile['bio'] as String?;
    final location = profile['location'] as String?;
    final imageUrl = profile['image_url'] as String?;
    final joinedSince = profile['joined_since'] as String?;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[900]! : Colors.grey[100]!;
    final textColor = isDark ? Colors.white : Colors.black87;
    final textSecondaryColor = isDark ? Colors.white70 : Colors.black54;

    return RefreshIndicator(
      onRefresh: () async {
        await _loadProfile();
        await _loadUserRoutes();
        await _loadUserStories();
        await _loadUserGuides();
      },
      color: AppTheme.darkGreen,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Card with Profile Image, Info, Bio, and Location
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              color: cardColor,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Profile Image
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppTheme.darkGreen,
                                    width: 2,
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 45,
                                  backgroundColor: AppTheme.darkGreen.withValues(alpha: 0.1),
                                  backgroundImage: imageUrl != null && imageUrl.isNotEmpty
                                      ? NetworkImage(imageUrl)
                                      : null,
                                  child: imageUrl == null || imageUrl.isEmpty
                                      ? Icon(
                                          Icons.person,
                                          size: 35,
                                          color: AppTheme.darkGreen,
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              // Name and Info
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      fullName,
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: textColor,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    // Username, Email, Joined Since, Location - Consistent layout
                                    if (username != null && username.isNotEmpty) ...[
                                      _buildInfoRow(
                                        Icons.person_outline,
                                        username,
                                        textSecondaryColor,
                                      ),
                                      const SizedBox(height: 4),
                                    ],
                                    _buildInfoRow(
                                      Icons.email_outlined,
                                      email,
                                      textSecondaryColor,
                                    ),
                                    if (joinedSince != null) ...[
                                      const SizedBox(height: 4),
                                      _buildInfoRow(
                                        Icons.calendar_today_outlined,
                                        'Joined ${_formatDate(joinedSince)}',
                                        textSecondaryColor,
                                      ),
                                    ],
                                    if (location != null && location.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      _buildInfoRow(
                                        Icons.location_on_outlined,
                                        location,
                                        textSecondaryColor,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          // Bio below
                          if (bio != null && bio.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.description_outlined,
                                      size: 16,
                                      color: AppTheme.darkGreen,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      bio,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.4,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Edit button
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton(
                        icon: Icon(
                          Icons.edit_rounded,
                          color: AppTheme.darkGreen,
                          size: 20,
                        ),
                        onPressed: () => _showEditProfileDialog(),
                        tooltip: 'Edit Profile',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Metrics Section
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vertical title
                Padding(
                  padding: const EdgeInsets.only(right: 12.0, top: 8.0),
                  child: RotatedBox(
                    quarterTurns: -1,
                    child: Text(
                      'STATS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
                // Metrics Grid
                Expanded(
                  child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
              childAspectRatio: 1.3,
              children: [
                _buildMetricCard(
                  context,
                  icon: Icons.route,
                  label: 'Trips',
                  value: _formatNumber(profile['trips_done']),
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
                _buildMetricCard(
                  context,
                  icon: Icons.speed,
                  label: 'Distance',
                  value: '${_formatNumber(profile['km_ridden'])} km',
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
                _buildMetricCard(
                  context,
                  icon: Icons.trending_up,
                  label: 'Elevation',
                  value: '${_formatNumber(profile['elevation_done'])} m',
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
                _buildMetricCard(
                  context,
                  icon: Icons.public,
                  label: 'Countries',
                  value: _formatNumber(profile['countries_done']),
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
                _buildMetricCard(
                  context,
                  icon: Icons.calendar_month,
                  label: 'Days',
                  value: _formatNumber(profile['days_ridden']),
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
                _buildMetricCard(
                  context,
                  icon: Icons.map,
                  label: 'Tiles',
                  value: _formatNumber(profile['tiles_done']),
                  cardColor: cardColor,
                  textColor: textColor,
                  textSecondaryColor: textSecondaryColor,
                ),
              ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Routes Section
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vertical title
                Padding(
                  padding: const EdgeInsets.only(right: 12.0, top: 8.0),
                  child: RotatedBox(
                    quarterTurns: -1,
                    child: Text(
                      'ROUTES',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: _isLoadingRoutes
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16.0),
                            child: CircularProgressIndicator(
                              color: AppTheme.darkGreen,
                            ),
                          ),
                        )
                      : _userRoutes.isEmpty
                          ? Card(
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              color: cardColor,
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Center(
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.route,
                                        size: 48,
                                        color: textSecondaryColor,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'No routes yet',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: textSecondaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 1,
                              ),
                              itemCount: _userRoutes.length,
                              itemBuilder: (context, index) {
                                final route = _userRoutes[index];
                                return RouteCard(
                                  route: route,
                                  onDeleted: _loadUserRoutes,
                                  showAuthor: false,
                                  cardColor: cardColor,
                                );
                              },
                            ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Stories Section
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vertical title
                Padding(
                  padding: const EdgeInsets.only(right: 12.0, top: 8.0),
                  child: RotatedBox(
                    quarterTurns: -1,
                    child: Text(
                      'STORIES',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: _isLoadingStories
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16.0),
                            child: CircularProgressIndicator(
                              color: AppTheme.darkGreen,
                            ),
                          ),
                        )
                      : _userStories.isEmpty
                          ? Card(
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              color: cardColor,
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Center(
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.book,
                                        size: 48,
                                        color: textSecondaryColor,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'No stories yet',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: textSecondaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 1,
                              ),
                              itemCount: _userStories.length,
                              itemBuilder: (context, index) {
                                final story = _userStories[index];
                                return StoryCard(
                                  story: story,
                                  onDeleted: _loadUserStories,
                                  showAuthor: false,
                                  cardColor: cardColor,
                                );
                              },
                            ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Guides Section
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vertical title
                Padding(
                  padding: const EdgeInsets.only(right: 12.0, top: 8.0),
                  child: RotatedBox(
                    quarterTurns: -1,
                    child: Text(
                      'GUIDES',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ),
                // Content
                Expanded(
                  child: _isLoadingGuides
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(
                            color: AppTheme.darkGreen,
                          ),
                        ),
                      )
                    : _userGuides.isEmpty
                        ? Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            color: cardColor,
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Center(
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.explore,
                                      size: 48,
                                      color: textSecondaryColor,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'No guides yet',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: textSecondaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 1,
                              ),
                              itemCount: _userGuides.length,
                              itemBuilder: (context, index) {
                                final guide = _userGuides[index];
                                return GuideCard(
                                  guide: guide,
                                  onDeleted: _loadUserGuides,
                                  showAuthor: false,
                                  cardColor: cardColor,
                                );
                              },
                            ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text, Color textColor) {
    return Row(
      children: [
        Icon(
          icon,
          size: 14,
          color: textColor,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: textColor,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color cardColor,
    required Color textColor,
    required Color textSecondaryColor,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: AppTheme.darkGreen,
              size: 22,
            ),
            const SizedBox(height: 4),
            Flexible(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: textSecondaryColor,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
