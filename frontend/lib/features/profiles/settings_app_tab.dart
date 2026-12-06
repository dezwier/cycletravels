import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:lfd_feedback/lfd_feedback.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/themes/app_theme.dart';

/// App settings: appearance, place labels, legal pages, version.
class SettingsAppTab extends StatelessWidget {
  const SettingsAppTab({
    super.key,
    required this.settings,
    required this.showPlaceLabels,
    required this.onShowPlaceLabelsChanged,
    this.scrollController,
  });

  final AppSettings settings;
  final bool showPlaceLabels;
  final ValueChanged<bool> onShowPlaceLabelsChanged;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          AppearanceRow(settings: settings),
          const SizedBox(height: 18),
          SettingsFormStyles.settingsRow(
            context: context,
            label: 'Place labels',
            description: 'City and region names on the map',
            control: Align(
              alignment: Alignment.centerRight,
              child: Switch(
                value: showPlaceLabels,
                activeTrackColor: AppTheme.darkGreen,
                onChanged: onShowPlaceLabelsChanged,
              ),
            ),
          ),
          const SizedBox(height: 18),
          SettingsFormStyles.settingsRow(
            context: context,
            label: 'Feedback',
            description: 'Questions, ideas or something not working? Send us a message.',
            control: Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => showFeedbackSheet(
                  context,
                  source: 'cycletravels',
                  email: FirebaseAuth.instance.currentUser?.email,
                ),
                child: const Text('Send'),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const _LegalLinks(),
          const SizedBox(height: 16),
          Text(
            'Version ${AppConfig.appVersion}',
            style: SettingsFormStyles.finePrintStyle(context),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }
}

/// Privacy, terms and deletion pages on learnfromdata.ai (opened in the browser).
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  static const _base = 'https://learnfromdata.ai/cycletravels';
  static const _links = [
    ('Privacy Policy', '$_base/privacy'),
    ('Terms and Conditions', '$_base/terms'),
    ('Delete data', '$_base/delete-data'),
    ('Delete account', '$_base/delete-account'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Legal',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        for (final (label, url) in _links)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(label),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => launchUrl(
              Uri.parse(url),
              mode: LaunchMode.externalApplication,
            ),
          ),
      ],
    );
  }
}
