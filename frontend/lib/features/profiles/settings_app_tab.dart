import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/themes/app_theme.dart';

/// App settings: appearance, place labels, legal pages, version.
class SettingsAppTab extends StatelessWidget {
  const SettingsAppTab({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.showPlaceLabels,
    required this.onShowPlaceLabelsChanged,
    this.scrollController,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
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
          _buildAppearanceRow(context),
          const SizedBox(height: 18),
          _buildPlaceLabelsRow(context),
          const SizedBox(height: 24),
          const _LegalLinks(),
          const SizedBox(height: 16),
          Text(
            'Version ${AppConfig.appVersion}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(
                alpha: 0.7,
              ),
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }

  OutlineInputBorder _outlineBorder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(
        color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
      ),
    );
  }

  TextStyle? _finePrint(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
    );
  }

  Widget _buildAppearanceRow(BuildContext context) {
    final theme = Theme.of(context);
    final outline = _outlineBorder(context);
    return _SettingRow(
      label: 'Appearance',
      description: 'Light, dark, or match the device',
      finePrintStyle: _finePrint(context),
      control: _DensePopupField<ThemeMode>(
        outlineBorder: outline,
        selectedChild: Text(
          switch (themeMode) {
            ThemeMode.light => 'Light',
            ThemeMode.dark => 'Dark',
            ThemeMode.system => 'Device',
          },
          style: theme.textTheme.bodyMedium,
          overflow: TextOverflow.ellipsis,
        ),
        entries: [
          _DensePopupEntry(
            value: ThemeMode.light,
            child: Text('Light', style: theme.textTheme.bodyMedium),
          ),
          _DensePopupEntry(
            value: ThemeMode.dark,
            child: Text('Dark', style: theme.textTheme.bodyMedium),
          ),
          _DensePopupEntry(
            value: ThemeMode.system,
            child: Text('Device', style: theme.textTheme.bodyMedium),
          ),
        ],
        onSelected: (value) {
          if (value != null) onThemeModeChanged(value);
        },
      ),
    );
  }

  Widget _buildPlaceLabelsRow(BuildContext context) {
    return _SettingRow(
      label: 'Place labels',
      description: 'City and region names on the map',
      finePrintStyle: _finePrint(context),
      control: Align(
        alignment: Alignment.centerRight,
        child: Switch(
          value: showPlaceLabels,
          activeTrackColor: AppTheme.darkGreen,
          onChanged: onShowPlaceLabelsChanged,
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.label,
    required this.description,
    required this.finePrintStyle,
    required this.control,
  });

  final String label;
  final String description;
  final TextStyle? finePrintStyle;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(description, style: finePrintStyle),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 160, child: control),
      ],
    );
  }
}

class _DensePopupField<T> extends StatelessWidget {
  const _DensePopupField({
    required this.outlineBorder,
    required this.selectedChild,
    required this.entries,
    required this.onSelected,
  });

  final InputBorder outlineBorder;
  final Widget selectedChild;
  final List<_DensePopupEntry<T>> entries;
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(shape: outlineBorder),
      child: SizedBox(
        height: 48,
        child: PopupMenuButton<T?>(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 220),
          offset: const Offset(0, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          onSelected: onSelected,
          itemBuilder: (context) => [
            for (final entry in entries)
              PopupMenuItem<T?>(
                value: entry.value,
                child: entry.child,
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Expanded(child: selectedChild),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DensePopupEntry<T> {
  const _DensePopupEntry({required this.value, required this.child});

  final T value;
  final Widget child;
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
