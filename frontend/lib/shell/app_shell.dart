import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/connect/connect_page.dart';
import '../features/guides/guides_page.dart';
import '../features/map/map_screen.dart';
import '../features/profiles/profile_page.dart';
import '../features/routes/routes_page.dart';
import '../features/stories/stories_page.dart';
import '../shared/services/api_service.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/theme_service.dart';
import 'map_bottom_chrome.dart';
import 'map_top_chrome.dart';
import 'profile_settings_bar.dart';
import 'shell_overlay_panel.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.themeService});

  final ThemeService themeService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final ApiService _apiService = ApiService();

  bool _profileOpen = false;
  bool _communityOpen = false;
  bool _routesOpen = false;
  bool _storiesOpen = false;
  bool _guidesOpen = false;

  int _profileRebuildKey = 0;
  Map<String, dynamic>? _hudProfile;

  bool get _anyOverlayOpen =>
      _profileOpen ||
      _communityOpen ||
      _routesOpen ||
      _storiesOpen ||
      _guidesOpen;

  @override
  void initState() {
    super.initState();
    _loadHudProfile();
  }

  Future<void> _loadHudProfile() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) {
      if (mounted) setState(() => _hudProfile = null);
      return;
    }
    try {
      final profile = await _apiService.getProfile(AuthService.userId!);
      if (mounted) setState(() => _hudProfile = profile);
    } catch (_) {
      if (mounted) setState(() => _hudProfile = null);
    }
  }

  void _closeOverlays() {
    final wasProfile = _profileOpen;
    setState(() {
      _profileOpen = false;
      _communityOpen = false;
      _routesOpen = false;
      _storiesOpen = false;
      _guidesOpen = false;
    });
    if (wasProfile) _loadHudProfile();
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
      _communityOpen = community;
      _routesOpen = routes;
      _storiesOpen = stories;
      _guidesOpen = guides;
    });
  }

  void _onAuthChanged() {
    setState(() => _profileRebuildKey++);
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
        value: _anyOverlayOpen &&
                Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              MapScreen(showControls: !_anyOverlayOpen),
              if (_profileOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  child: Column(
                    children: [
                      ProfileSettingsBar(
                        themeService: widget.themeService,
                      ),
                      Expanded(
                        child: ProfilePage(
                          key: ValueKey(_profileRebuildKey),
                          themeService: widget.themeService,
                          onAuthSuccess: _onAuthChanged,
                        ),
                      ),
                      ProfileSettingsFooter(onLogout: () {
                        _onAuthChanged();
                        _closeOverlays();
                      }),
                    ],
                  ),
                ),
              if (_communityOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  child: const ConnectPage(),
                ),
              if (_routesOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  child: const RoutesPage(),
                ),
              if (_storiesOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  child: const StoriesPage(),
                ),
              if (_guidesOpen)
                ShellOverlayPanel(
                  onClose: _closeOverlays,
                  child: const GuidesPage(),
                ),
              if (!_anyOverlayOpen) ...[
                const MapTopFade(),
                MapTopChrome(
                  profile: _hudProfile,
                  onOpenProfile: () => _openOnly(profile: true),
                  onOpenCommunity: () => _openOnly(community: true),
                ),
                MapBottomChrome(
                  onOpenRoutes: () => _openOnly(routes: true),
                  onOpenStories: () => _openOnly(stories: true),
                  onOpenGuides: () => _openOnly(guides: true),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
