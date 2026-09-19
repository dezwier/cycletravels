import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/connect/connect_page.dart';
import '../features/guides/guides_page.dart';
import '../features/map/map_screen.dart';
import '../features/profiles/profile_page.dart';
import '../features/routes/routes_page.dart';
import '../features/stories/stories_page.dart';
import '../shared/services/activity_api_service.dart';
import '../shared/services/api_service.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/profile_avatar_cache.dart';
import '../shared/services/theme_service.dart';
import 'map_bottom_chrome.dart';
import 'map_top_chrome.dart';
import 'shell_overlay_panel.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.themeService});

  final ThemeService themeService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final ApiService _apiService = ApiService();
  final ActivityApiService _activityApi = ActivityApiService();

  bool _profileOpen = false;
  bool _profileMounted = false;
  bool _communityOpen = false;
  bool _routesOpen = false;
  bool _storiesOpen = false;
  bool _guidesOpen = false;

  int _profileRebuildKey = 0;
  Map<String, dynamic>? _hudProfile;
  final GlobalKey<ConnectPageState> _connectKey = GlobalKey<ConnectPageState>();
  final GlobalKey<RoutesPageState> _routesKey = GlobalKey<RoutesPageState>();
  final GlobalKey<StoriesPageState> _storiesKey = GlobalKey<StoriesPageState>();
  final GlobalKey<GuidesPageState> _guidesKey = GlobalKey<GuidesPageState>();

  bool get _anyOverlayOpen =>
      _profileOpen ||
      _communityOpen ||
      _routesOpen ||
      _storiesOpen ||
      _guidesOpen;

  @override
  void initState() {
    super.initState();
    RideMapRefresh.tick.addListener(_onRidesChanged);
    _loadHudProfile();
  }

  @override
  void dispose() {
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    super.dispose();
  }

  void _onRidesChanged() => _loadHudProfile();

  Future<void> _loadHudProfile() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      if (mounted) setState(() => _hudProfile = null);
      return;
    }
    try {
      final profile = await _apiService.getProfile(AuthService.userId!);
      try {
        final stats = await _activityApi.getStats();
        final km = stats['all_time'] is Map
            ? (stats['all_time'] as Map)['km']
            : null;
        if (km != null) profile['km_ridden'] = km;
      } catch (_) {}
      ProfileAvatarCache.retain((profile['image_url'] as String?) ?? '');
      if (mounted) setState(() => _hudProfile = profile);
    } catch (_) {
      if (mounted && _hudProfile == null) {
        setState(() => _hudProfile = null);
      }
    }
  }

  void _closeOverlays() {
    setState(() {
      _profileOpen = false;
      _communityOpen = false;
      _routesOpen = false;
      _storiesOpen = false;
      _guidesOpen = false;
    });
  }

  void _openOnly({
    bool profile = false,
    bool community = false,
    bool routes = false,
    bool stories = false,
    bool guides = false,
  }) {
    setState(() {
      _profileOpen = profile;
      if (profile) _profileMounted = true;
      _communityOpen = community;
      _routesOpen = routes;
      _storiesOpen = stories;
      _guidesOpen = guides;
    });
  }

  void _onAuthChanged() {
    setState(() => _profileRebuildKey++);
    if (!AuthService.isLoggedIn) ProfileAvatarCache.release();
    _loadHudProfile();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_anyOverlayOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeOverlays();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            _anyOverlayOpen && Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              MapScreen(
                showControls: !_anyOverlayOpen,
                freezeGestures: _anyOverlayOpen,
              ),
              if (_profileMounted)
                Offstage(
                  offstage: !_profileOpen,
                  child: TickerMode(
                    enabled: _profileOpen,
                    child: ShellOverlayPanel(
                      onClose: _closeOverlays,
                      child: ProfilePage(
                        key: ValueKey(_profileRebuildKey),
                        themeService: widget.themeService,
                        initialProfile: _hudProfile,
                        onAuthSuccess: _onAuthChanged,
                        onLogout: _onAuthChanged,
                        onProfileUpdated: _loadHudProfile,
                      ),
                    ),
                  ),
                ),
              if (_communityOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  onCreate: () => _connectKey.currentState?.createTopic(),
                  child: ConnectPage(key: _connectKey),
                ),
              if (_routesOpen)
                ShellOverlayPanel(
                  opaque: false,
                  onClose: _closeOverlays,
                  onCreate: () => _routesKey.currentState?.create(),
                  child: RoutesPage(key: _routesKey),
                ),
              if (_storiesOpen)
                ShellOverlayPanel(
                  opaque: false,
                  onClose: _closeOverlays,
                  onCreate: () => _storiesKey.currentState?.create(),
                  child: StoriesPage(key: _storiesKey),
                ),
              if (_guidesOpen)
                ShellOverlayPanel(
                  opaque: false,
                  onClose: _closeOverlays,
                  onCreate: () => _guidesKey.currentState?.create(),
                  child: GuidesPage(key: _guidesKey),
                ),
              if (!_anyOverlayOpen) ...[
                const MapTopFade(),
                MapBottomChrome(
                  onOpenRoutes: () => _openOnly(routes: true),
                  onOpenStories: () => _openOnly(stories: true),
                  onOpenGuides: () => _openOnly(guides: true),
                ),
              ],
              MapTopChrome(
                visible: !_anyOverlayOpen,
                profile: _hudProfile,
                onOpenProfile: () => _openOnly(profile: true),
                onOpenCommunity: () => _openOnly(community: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
