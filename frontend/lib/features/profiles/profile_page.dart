import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/theme_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shell/shell_overlay_panel.dart';
import 'sign_in_page.dart';
import 'profile_edit_form.dart';
import 'profile_settings_sheet.dart';
import 'ride_stats.dart';
import 'widgets/profile_header_card.dart';
import 'widgets/profile_stats_section.dart';
import 'widgets/profile_content_section.dart';
import 'widgets/profile_section_wrapper.dart';

class ProfilePage extends StatefulWidget {
  final ThemeService themeService;
  final Map<String, dynamic>? initialProfile;
  final VoidCallback? onAuthSuccess;
  final VoidCallback? onLogout;
  final VoidCallback? onProfileUpdated;

  const ProfilePage({
    super.key,
    required this.themeService,
    this.initialProfile,
    this.onAuthSuccess,
    this.onLogout,
    this.onProfileUpdated,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ApiService _apiService = ApiService();
  final ActivityApiService _activityApi = ActivityApiService();
  late Map<String, dynamic>? _profileData;
  RideStatsPayload _rideStats = RideStatsPayload.empty;
  late bool _isLoading;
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
    _profileData = widget.initialProfile == null
        ? null
        : Map<String, dynamic>.from(widget.initialProfile!);
    _isLoading = AuthService.isLoggedIn && _profileData == null;
    RideMapRefresh.tick.addListener(_onRidesChanged);
    if (AuthService.isLoggedIn) {
      _loadProfile(showSpinner: false);
    }
  }

  @override
  void didUpdateWidget(ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_profileData == null && widget.initialProfile != null) {
      _profileData = Map<String, dynamic>.from(widget.initialProfile!);
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    super.dispose();
  }

  void _onRidesChanged() {
    if (AuthService.isLoggedIn) {
      _loadRideStats();
    }
  }

  Future<void> _loadProfile({bool showSpinner = true}) async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    if (showSpinner && _profileData == null) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final profile = await _apiService.getProfile(AuthService.userId!);
      setState(() {
        _profileData = profile;
        _isLoading = false;
        _error = null;
      });
      widget.onProfileUpdated?.call();
      _loadRideStats();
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

  Future<void> _loadRideStats() async {
    if (!AuthService.isLoggedIn) return;
    try {
      final raw = await _activityApi.getStats();
      if (!mounted) return;
      setState(() {
        _rideStats = RideStatsPayload.fromJson(raw);
      });
    } catch (e) {
      debugPrint('Error loading ride stats: $e');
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

  void _showSettings() {
    ProfileSettingsSheet.show(context, themeService: widget.themeService);
  }

  Future<void> _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    setState(() {
      _profileData = null;
      _rideStats = RideStatsPayload.empty;
      _userRoutes = [];
      _userStories = [];
      _userGuides = [];
      _isLoading = false;
      _error = null;
    });
    widget.onLogout?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Logged out successfully'),
        backgroundColor: AppTheme.darkGreen,
      ),
    );
  }

  Widget _actionRow({required bool showLogout}) {
    return ProfileActionRow(
      onSettings: _showSettings,
      onLogout: showLogout ? _logout : null,
    );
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
          _loadProfile(showSpinner: false);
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _actionRow(showLogout: false),
          ),
          Expanded(child: SignInPage(onAuthSuccess: _onAuthSuccess)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _actionRow(showLogout: true),
        ),
        Expanded(child: _buildLoggedInBody(context)),
      ],
    );
  }

  Widget _buildLoggedInBody(BuildContext context) {
    if (_isLoading && _profileData == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.darkGreen),
      );
    }

    if (_error != null && _profileData == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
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
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
      return const Center(child: Text('No profile data available'));
    }

    final profile = _profileData!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[900]! : Colors.grey[100]!;
    final textColor = isDark ? Colors.white : Colors.black87;
    final textSecondaryColor = isDark ? Colors.white70 : Colors.black54;

    return RefreshIndicator(
      onRefresh: () async {
        await _loadProfile(showSpinner: false);
        await _loadUserRoutes();
        await _loadUserStories();
        await _loadUserGuides();
      },
      color: AppTheme.darkGreen,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          ShellOverlayPanel.contentBottomInset(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileSectionWrapper(
              title: 'Bio',
              child: ProfileHeaderCard(
                profile: profile,
                cardColor: cardColor,
                textColor: textColor,
                textSecondaryColor: textSecondaryColor,
                onEditPressed: _showEditProfileDialog,
                formatDate: _formatDate,
              ),
            ),
            const SizedBox(height: 16),
            ProfileStatsSection(
              stats: _rideStats,
              cardColor: cardColor,
              textColor: textColor,
              textSecondaryColor: textSecondaryColor,
            ),
            const SizedBox(height: 16),
            ProfileRoutesSection(
              isLoading: _isLoadingRoutes,
              routes: _userRoutes,
              onDeleted: _loadUserRoutes,
              cardColor: cardColor,
            ),
            const SizedBox(height: 16),
            ProfileStoriesSection(
              isLoading: _isLoadingStories,
              stories: _userStories,
              onDeleted: _loadUserStories,
              cardColor: cardColor,
            ),
            const SizedBox(height: 16),
            ProfileGuidesSection(
              isLoading: _isLoadingGuides,
              guides: _userGuides,
              onDeleted: _loadUserGuides,
              cardColor: cardColor,
            ),
          ],
        ),
      ),
    );
  }
}
