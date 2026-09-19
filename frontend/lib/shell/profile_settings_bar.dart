import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/themes/app_theme.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/theme_service.dart';

/// Dark mode, version, and logout for the profile overlay.
class ProfileSettingsBar extends StatelessWidget {
  const ProfileSettingsBar({
    super.key,
    required this.themeService,
  });

  final ThemeService themeService;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeService,
      builder: (context, _) {
        final isDark = themeService.isDarkMode;
        return Material(
          color: isDark ? Colors.grey[900] : Colors.grey[100],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
            child: Row(
              children: [
                const Icon(Icons.dark_mode, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Dark Mode',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
                Switch(
                  value: isDark,
                  activeThumbColor: AppTheme.darkGreen,
                  onChanged: (value) {
                    themeService.setThemeMode(
                      value ? ThemeMode.dark : ThemeMode.light,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ProfileSettingsFooter extends StatelessWidget {
  const ProfileSettingsFooter({
    super.key,
    this.onLogout,
  });

  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Text(
            'Version ${AppConfig.appVersion}',
            style: TextStyle(
              color: secondary?.withValues(alpha: 0.7),
              fontSize: 12,
            ),
          ),
          const Spacer(),
          if (AuthService.isLoggedIn)
            TextButton.icon(
              onPressed: () {
                AuthService.logout();
                onLogout?.call();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Logged out successfully'),
                    backgroundColor: AppTheme.darkGreen,
                  ),
                );
              },
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Logout'),
            ),
        ],
      ),
    );
  }
}
