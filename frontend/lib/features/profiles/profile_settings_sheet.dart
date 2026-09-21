import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/theme_service.dart';
import '../map/map_settings_store.dart';
import 'ride_import_section.dart';

/// Dark mode, ride import, and version for the profile Settings sheet.
class ProfileSettingsSheet extends StatelessWidget {
  const ProfileSettingsSheet({super.key, required this.themeService});

  final ThemeService themeService;

  static Future<void> show(
    BuildContext context, {
    required ThemeService themeService,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ProfileSettingsSheet(themeService: themeService),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        themeService,
        MapSettingsStore.instance,
      ]),
      builder: (context, _) {
        final isDark = themeService.isDarkMode;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.88,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Dark Mode'),
                    secondary: const Icon(Icons.dark_mode_outlined),
                    value: isDark,
                    onChanged: (value) {
                      themeService.setThemeMode(
                        value ? ThemeMode.dark : ThemeMode.light,
                      );
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Place labels'),
                    subtitle: const Text('City and region names on the map'),
                    secondary: const Icon(Icons.place_outlined),
                    value: MapSettingsStore.instance.showPlaceLabels,
                    activeTrackColor: AppTheme.darkGreen,
                    onChanged: MapSettingsStore.instance.setShowPlaceLabels,
                  ),
                  if (AuthService.isLoggedIn) ...[
                    const Divider(height: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Ride import',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const RideImportSection(),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Version ${AppConfig.appVersion}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Settings | Logout row matching Mesozoica’s profile header actions.
class ProfileActionRow extends StatelessWidget {
  const ProfileActionRow({super.key, required this.onSettings, this.onLogout});

  final VoidCallback onSettings;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.darkGreen;
    final textStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w500);

    Widget button({
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
    }) {
      return Expanded(
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18, color: color),
          label: Text(label, style: textStyle),
          style: TextButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 14),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: Row(
        children: [
          button(
            icon: Icons.settings_outlined,
            label: 'Settings',
            onPressed: onSettings,
          ),
          if (onLogout != null)
            button(icon: Icons.logout, label: 'Logout', onPressed: onLogout!),
        ],
      ),
    );
  }
}
