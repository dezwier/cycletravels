import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/cache/app_cache.dart';
import '../../shared/services/account_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/theme_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shell/shell_overlay_panel.dart';
import 'sign_in_page.dart';
import 'profile_settings_sheet.dart';
import 'more_stats_sheet.dart';
import 'more_stats_store.dart';
import 'ride_stats.dart';
import 'widgets/profile_header_card.dart';
import 'widgets/profile_stats_section.dart';
import 'widgets/profile_content_section.dart';
import '../../shared/widgets/app_banner.dart';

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
  bool _rideStatsReady = false;
  late bool _isLoading;
  String? _error;
  List<Map<String, dynamic>> _userStories = [];
  bool _isLoadingStories = false;
  bool _statsOpen = false;
  ValueNotifier<bool>? _coverChrome;

  @override
  void initState() {
    super.initState();
    _profileData = widget.initialProfile == null
        ? AuthService.profile
        : Map<String, dynamic>.from(widget.initialProfile!);
    _isLoading = AuthService.isLoggedIn && _profileData == null;
    unawaited(MoreStatsStore.instance.ensure());
    RideMapRefresh.tick.addListener(_onRidesChanged);
    if (AuthService.isLoggedIn) {
      _loadProfile(showSpinner: false);
      _loadRideStats();
      _loadUserStories();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _coverChrome = ShellOverlayScope.maybeOf(context)?.coverChrome;
  }

  @override
  void didUpdateWidget(ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_profileData == null) {
      final incoming = widget.initialProfile ?? AuthService.profile;
      if (incoming != null) {
        _profileData = Map<String, dynamic>.from(incoming);
        _isLoading = false;
      }
    }
  }

  @override
  void dispose() {
    if (_statsOpen) _coverChrome?.value = false;
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    super.dispose();
  }

  void _setStatsOpen(bool open) {
    setState(() => _statsOpen = open);
    _coverChrome?.value = open;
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
      await AuthService.saveProfile(profile);
      if (!mounted) return;
      setState(() {
        _profileData = profile;
        _isLoading = false;
        _error = null;
      });
      widget.onProfileUpdated?.call();
      _loadRideStats();
      _loadUserStories();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_profileData == null) _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String? get _statsCacheKey {
    final userId = AuthService.userId;
    if (userId == null || userId.isEmpty) return null;
    return 'profile/$userId/ride-stats';
  }

  String? get _storiesCacheKey {
    final userId = AuthService.userId;
    if (userId == null || userId.isEmpty) return null;
    return 'profile/$userId/stories';
  }

  Future<void> _loadRideStats() async {
    if (!AuthService.isLoggedIn) return;
    final key = _statsCacheKey;
    if (!_rideStatsReady && key != null) {
      final cached = await AppCache.instance.read(key);
      if (!mounted) return;
      if (cached != null && !_rideStatsReady) {
        setState(() {
          _rideStats = RideStatsPayload.fromJson(cached);
          _rideStatsReady = true;
        });
      }
    }
    try {
      final raw = await _activityApi.getStats();
      if (!mounted) return;
      setState(() {
        _rideStats = RideStatsPayload.fromJson(raw);
        _rideStatsReady = true;
      });
      if (key != null) await AppCache.instance.write(key, raw);
    } catch (e) {
      debugPrint('Error loading ride stats: $e');
    }
  }

  List<Map<String, dynamic>> _storyList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  Future<void> _loadUserStories() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      return;
    }
    final key = _storiesCacheKey;
    if (_userStories.isEmpty && key != null) {
      final cached = await AppCache.instance.read(key);
      if (!mounted) return;
      final stories = _storyList(cached?['items']);
      if (stories.isNotEmpty && _userStories.isEmpty) {
        setState(() {
          _userStories = stories;
          _isLoadingStories = false;
        });
      }
    }
    if (_userStories.isEmpty && mounted) {
      setState(() => _isLoadingStories = true);
    }

    try {
      final userStories = await _apiService.getAllStories(
        profileId: AuthService.userId,
      );
      if (!mounted) return;
      setState(() {
        _userStories = userStories;
        _isLoadingStories = false;
      });
      if (key != null) {
        await AppCache.instance.write(key, {'items': userStories});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingStories = false;
      });
    }
  }

  void _onAuthSuccess() {
    setState(() {});
    if (AuthService.isLoggedIn) {
      _loadProfile();
    }
    widget.onAuthSuccess?.call();
  }

  Future<void> _showSettings() async {
    await ProfileSettingsSheet.show(
      context,
      themeService: widget.themeService,
      profile: _profileData,
      onProfileUpdated: (updated) {
        if (!mounted) return;
        setState(() => _profileData = updated);
        unawaited(AuthService.saveProfile(updated));
        widget.onProfileUpdated?.call();
      },
    );
    // Deleting the account in the sheet signs the rider out.
    if (!mounted) return;
    if (AuthService.isLoggedIn) {
      _loadProfile();
    } else {
      _clearSignedOut();
    }
  }

  Future<void> _logout() async {
    await AccountService.signOut();
    if (!mounted) return;
    _clearSignedOut();
    AppBanner.show(context, 'Logged out successfully');
  }

  void _clearSignedOut() {
    setState(() {
      _profileData = null;
      _rideStats = RideStatsPayload.empty;
      _rideStatsReady = false;
      _userStories = [];
      _isLoading = false;
      _error = null;
    });
    widget.onLogout?.call();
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

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return SignInPage(
        onAuthSuccess: _onAuthSuccess,
        header: _actionRow(showLogout: false),
      );
    }

    return _buildLoggedInBody(context);
  }

  List<Widget> _loggedInScrollChildren(BuildContext context) {
    final actions = _actionRow(showLogout: true);

    if (_isLoading && _profileData == null) {
      return [actions];
    }

    if (_error != null && _profileData == null) {
      return [
        actions,
        const SizedBox(height: 48),
        Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
        const SizedBox(height: 16),
        Text(
          'Error loading profile',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.error,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 24),
        Center(
          child: ElevatedButton.icon(
            onPressed: _loadProfile,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.darkGreen,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ];
    }

    if (_profileData == null) {
      return [
        actions,
        const SizedBox(height: 48),
        const Center(child: Text('No profile data available')),
      ];
    }

    final profile = _profileData!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = AppTheme.cardFill(context);
    final textColor = isDark ? Colors.white : Colors.black87;
    final textSecondaryColor = isDark ? Colors.white70 : Colors.black54;

    return [
      actions,
      const SizedBox(height: 8),
      ProfileHeaderCard(
        profile: profile,
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
        formatDate: _formatDate,
      ),
      const SizedBox(height: 16),
      ProfileStatsSection(
        stats: _rideStats,
        loading: !_rideStatsReady,
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
        onMore: () => _setStatsOpen(true),
      ),
      const SizedBox(height: 16),
      ProfileStoriesSection(
        isLoading: _isLoadingStories,
        stories: _userStories,
        onDeleted: _loadUserStories,
        cardColor: cardColor,
      ),
    ];
  }

  Widget _buildLoggedInBody(BuildContext context) {
    return Stack(
      children: [_profileScroll(context), if (_statsOpen) _statsLayer()],
    );
  }

  Widget _statsLayer() {
    final theme = Theme.of(context);
    final sheetColor =
        theme.bottomSheetTheme.backgroundColor ?? theme.colorScheme.surface;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => _setStatsOpen(false),
            behavior: HitTestBehavior.opaque,
            child: const ColoredBox(color: Colors.black54),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            color: sheetColor,
            elevation: 8,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: MoreStatsSheet(onClose: () => _setStatsOpen(false)),
          ),
        ),
      ],
    );
  }

  Widget _profileScroll(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        await _loadProfile(showSpinner: false);
        await _loadUserStories();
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
          children: _loggedInScrollChildren(context),
        ),
      ),
    );
  }
}
