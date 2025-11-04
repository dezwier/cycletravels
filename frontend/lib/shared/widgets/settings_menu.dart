import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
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

  void _handleLogout(BuildContext context) {
    if (!mounted) return;
    
    // Logout immediately without confirmation
    AuthService.logout();
    widget.onLogout?.call();
    
    // Use a post-frame callback to show snackbar after popup closes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Logged out successfully'),
            backgroundColor: AppTheme.darkGreen,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.themeService.isDarkMode;
    final currentAuthState = AuthService.isLoggedIn;
    
    return PopupMenuButton<String>(
      icon: Icon(
        Icons.more_vert,
        color: isDark ? Colors.white : Colors.black87,
      ),
      onSelected: (String value) {
        if (value == 'logout' && mounted) {
          _handleLogout(context);
        }
      },
      itemBuilder: (BuildContext popupContext) {
        // Capture theme values at build time to avoid accessing disposed context
        final dividerColor = Theme.of(popupContext).dividerColor;
        
        return [
          PopupMenuItem<String>(
            enabled: false,
            child: ListenableBuilder(
              listenable: widget.themeService,
              builder: (context, _) {
                if (!mounted) return const SizedBox.shrink();
                
                final currentDarkMode = widget.themeService.isDarkMode;
                final currentTextColor = currentDarkMode ? Colors.white : Colors.black87;
                
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Dark Mode',
                      style: TextStyle(
                        color: currentTextColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Switch(
                      value: currentDarkMode,
                      onChanged: (value) {
                        if (mounted) {
                          widget.themeService.setDarkMode(value);
                        }
                      },
                      activeThumbColor: AppTheme.darkGreen,
                    ),
                  ],
                );
              },
            ),
          ),
          if (currentAuthState) ...[
            PopupMenuDivider(
              color: dividerColor,
            ),
            PopupMenuItem<String>(
              value: 'logout',
              child: ListenableBuilder(
                listenable: widget.themeService,
                builder: (context, _) {
                  if (!mounted) return const SizedBox.shrink();
                  
                  final currentDarkMode = widget.themeService.isDarkMode;
                  final currentTextColor = currentDarkMode ? Colors.white : Colors.black87;
                  
                  return Row(
                    children: [
                      Icon(
                        Icons.logout,
                        size: 20,
                        color: currentTextColor,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Logout',
                        style: TextStyle(
                          color: currentTextColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ];
      },
    );
  }
}

