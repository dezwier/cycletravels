import 'package:flutter/material.dart';
import 'routes/map_page.dart';
import 'routes/routes_page.dart';
import 'stories/stories_page.dart';
import 'guides/guides_page.dart';
import 'connect/connect_page.dart';
import 'store/store_page.dart';
import 'profiles/profile_page.dart';
import '../core/themes/app_theme.dart';
import '../shared/services/theme_service.dart';
import '../shared/services/auth_service.dart';
import '../shared/widgets/settings_menu.dart';

class MainNavigation extends StatefulWidget {
  final ThemeService themeService;

  const MainNavigation({
    super.key,
    required this.themeService,
  });

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  int _rebuildKey = 0;

  List<Widget> get _pages => [
        const MapPage(),
        const RoutesPage(),
        const StoriesPage(),
        const GuidesPage(),
        const ConnectPage(),
        const StorePage(),
      ];

  void rebuildProfile() {
    setState(() {
      _rebuildKey++;
    });
  }

  void _onAuthStateChanged() {
    // Rebuild when auth state changes to update SettingsMenu
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            // Custom top bar
            Container(
              height: kToolbarHeight,
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    // Left side: Profile button
                    IconButton(
                      icon: Icon(
                        Icons.person,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                      onPressed: () {
                        // Open profile page
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => Scaffold(
                              appBar: AppBar(
                                title: const Text('Profile'),
                                leading: IconButton(
                                  icon: Icon(
                                    Icons.arrow_back,
                                    color: Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ),
                              body: ProfilePage(
                                key: ValueKey(_rebuildKey),
                                themeService: widget.themeService,
                                onAuthSuccess: _onAuthStateChanged,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    // Center: Cycle Travels title (centered)
                    Expanded(
                      child: Center(
                        child: Text(
                          'Cycle Travels',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    // Right side: Settings menu
                    SettingsMenu(
                      key: ValueKey(AuthService.isLoggedIn),
                      themeService: widget.themeService,
                      onLogout: () {
                        // Rebuild the profile page to show sign-in/sign-up tabs
                        setState(() {
                          _rebuildKey++;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            // Page content
            Expanded(
              child: _pages[_currentIndex],
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (int index) {
                setState(() {
                  _currentIndex = index;
                });
              },
              backgroundColor: Colors.transparent,
              indicatorColor: AppTheme.darkGreen.withValues(alpha: 0.2),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              height: 65,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map),
              selectedIcon: Icon(Icons.map, color: AppTheme.darkGreen),
              label: 'Map',
            ),
            NavigationDestination(
              icon: Icon(Icons.route),
              selectedIcon: Icon(Icons.route, color: AppTheme.darkGreen),
              label: 'Routes',
            ),
            NavigationDestination(
              icon: Icon(Icons.book),
              selectedIcon: Icon(Icons.book, color: AppTheme.darkGreen),
              label: 'Stories',
            ),
            NavigationDestination(
              icon: Icon(Icons.explore),
              selectedIcon: Icon(Icons.explore, color: AppTheme.darkGreen),
              label: 'Guides',
            ),
            NavigationDestination(
              icon: Icon(Icons.people),
              selectedIcon: Icon(Icons.people, color: AppTheme.darkGreen),
              label: 'Connect',
            ),
            NavigationDestination(
              icon: Icon(Icons.store),
              selectedIcon: Icon(Icons.store, color: AppTheme.darkGreen),
              label: 'Store',
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }
}

