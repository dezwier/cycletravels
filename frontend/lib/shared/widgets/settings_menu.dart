import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../core/config/app_config.dart';
import '../services/theme_service.dart';
import '../services/auth_service.dart';

class SettingsMenu extends StatefulWidget {
  final ThemeService themeService;
  final VoidCallback? onLogout;

  const SettingsMenu({
    super.key,
    required this.themeService,
    this.onLogout,
  });

  @override
  State<SettingsMenu> createState() => _SettingsMenuState();

  static Widget buildDrawer(
    BuildContext context,
    ThemeService themeService,
    VoidCallback? onLogout,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    
    return ListenableBuilder(
      listenable: themeService,
      builder: (context, _) {
        final isDark = themeService.isDarkMode;
        final currentTextColor = isDark ? Colors.white : Colors.black87;
        final backgroundColor = isDark ? Colors.grey[900] : Colors.white;
        final currentAuthState = AuthService.isLoggedIn;
        
        return Drawer(
          width: screenWidth * 0.7,
          backgroundColor: backgroundColor,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      'Settings',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: currentTextColor,
                      ),
                    ),
                  ),
                  const Divider(),
                  // Dark mode switch
                  SwitchListTile(
                    title: Text(
                      'Dark Mode',
                      style: TextStyle(
                        color: currentTextColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    value: isDark,
                    onChanged: (bool value) {
                      themeService.setThemeMode(
                        value ? ThemeMode.dark : ThemeMode.light,
                      );
                    },
                    activeColor: AppTheme.darkGreen,
                  ),
                  // Spacer to push logout and version to bottom
                  const Spacer(),
                  // App version
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Text(
                      'Version ${AppConfig.appVersion}',
                      style: TextStyle(
                        color: currentTextColor.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  // Logout section at bottom
                  if (currentAuthState) ...[
                    const Divider(),
                    ListTile(
                      leading: Icon(
                        Icons.logout,
                        color: currentTextColor,
                      ),
                      title: Text(
                        'Logout',
                        style: TextStyle(
                          color: currentTextColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onTap: () {
                        // Close the drawer first
                        Navigator.of(context).pop();
                        
                        // Logout immediately without confirmation
                        AuthService.logout();
                        onLogout?.call();
                        
                        // Use a post-frame callback to show snackbar after drawer closes
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Logged out successfully'),
                                backgroundColor: AppTheme.darkGreen,
                              ),
                            );
                          }
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          );
      },
    );
  }
}

class _SettingsMenuState extends State<SettingsMenu> {
  @override
  void initState() {
    super.initState();
    widget.themeService.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    widget.themeService.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.themeService.isDarkMode;
    
    return IconButton(
      icon: Icon(
        Icons.menu,
        color: isDark ? Colors.white : Colors.black87,
      ),
      onPressed: () {
        Scaffold.of(context).openDrawer();
      },
    );
  }
}

