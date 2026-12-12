import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lfd_ui/lfd_ui.dart';

import '../core/themes/app_theme.dart';
import '../features/map/ride_line_style.dart';
import '../widgets/brand_logo.dart';
import 'web_map_store.dart';

/// The side panel: totals, then every travel; choosing one fades the other rides.
class TravelPanel extends StatelessWidget {
  const TravelPanel({
    super.key,
    required this.store,
    required this.onTravel,
    required this.onSignIn,
    this.onUpload,
  });

  final WebMapStore store;
  final ValueChanged<String?> onTravel;
  final VoidCallback? onSignIn;
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppTheme.cardFill(context),
      borderRadius: AppTheme.cardRadius,
      elevation: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppTheme.cardRadius,
          boxShadow: AppTheme.cardShadows(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  const BrandLogo(size: 36),
                  const SizedBox(width: 10),
                  Text('Cycle Travels', style: theme.textTheme.titleLarge),
                ],
              ),
            ),
            if (store.isExample) _ExampleNote(rider: store.exampleRider, onSignIn: onSignIn),
            _Totals(store: store),
            const Divider(height: 1),
            Expanded(child: _list(context)),
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    if (store.loading) {
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (var i = 0; i < 5; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: SizedBox(height: 56, child: PulsePlaceholder(borderRadius: AppTheme.cardRadius)),
            ),
        ],
      );
    }
    if (store.error != null) {
      return Padding(padding: const EdgeInsets.all(16), child: Text(store.error!));
    }
    final noRides = (store.rides['features'] as List? ?? const []).isEmpty;
    if (noRides && !store.isExample) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('No rides yet. Upload GPX files, or a zip of them, to put your rides on the map.'),
            const SizedBox(height: 12),
            if (onUpload != null)
              FilledButton.icon(
                onPressed: onUpload,
                icon: const Icon(Icons.upload_file),
                label: const Text('Upload rides'),
              ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        _TravelTile(
          title: store.isExample ? 'All travels' : 'All rides',
          subtitle: '${store.travels.length} travels',
          color: null,
          selected: store.travelId == null,
          onTap: () => onTravel(null),
        ),
        for (final travel in store.travels)
          _TravelTile(
            title: travel.title,
            subtitle: _subtitle(travel),
            color: RideLineStyle.parse(travel.routeColor),
            selected: store.travelId == travel.id,
            onTap: () => onTravel(travel.id),
          ),
      ],
    );
  }

  static String _subtitle(WebTravel travel) {
    final parts = <String>[];
    final first = travel.firstAt, last = travel.lastAt;
    if (first != null) {
      final from = DateFormat('MMM y').format(first.toLocal());
      final to = last == null ? from : DateFormat('MMM y').format(last.toLocal());
      parts.add(from == to ? from : '$from – $to');
    }
    final km = (travel.distanceM ?? 0) / 1000;
    if (km > 0) parts.add('${NumberFormat.decimalPattern().format(km.round())} km');
    parts.add('${travel.rides} ${travel.rides == 1 ? 'ride' : 'rides'}');
    return parts.join(' · ');
  }
}

class _ExampleNote extends StatelessWidget {
  const _ExampleNote({required this.rider, required this.onSignIn});

  final String? rider;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    final who = rider == null ? 'a rider' : rider!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.darkGreen.withValues(alpha: 0.1),
        borderRadius: AppTheme.cardRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('An example: the travels of $who.'),
          const SizedBox(height: 4),
          Text(
            onSignIn == null
                ? 'Sign in with the Cycle Travels app to map your own rides.'
                : 'Sign in to put your own rides on the map.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.store});

  final WebMapStore store;

  @override
  Widget build(BuildContext context) {
    final t = store.totals;
    final number = NumberFormat.decimalPattern();
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          store.loading
              ? const SizedBox(width: 56, height: 22, child: PulsePlaceholder(borderRadius: AppTheme.cardRadius))
              : Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        children: [
          stat(number.format(t.rides), 'rides'),
          stat(number.format((t.distanceM / 1000).round()), 'km'),
          stat(number.format(t.elevationM.round()), 'm climbed'),
        ],
      ),
    );
  }
}

class _TravelTile extends StatelessWidget {
  const _TravelTile({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      selected: selected,
      selectedTileColor: AppTheme.darkGreen.withValues(alpha: 0.12),
      selectedColor: Theme.of(context).colorScheme.onSurface,
      leading: color == null
          ? const Icon(Icons.public, color: AppTheme.darkGreen)
          : Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }
}
