import 'package:flutter/material.dart';

import '../../../shared/widgets/detail_screen_style.dart';
import '../exploration_stats.dart';
import 'world_overview_map.dart';

/// Countries and explorations maps shown on the ride stats sheet.
class ProfileWorldSections extends StatelessWidget {
  const ProfileWorldSections({super.key, required this.exploration, this.only});

  final ExplorationStats exploration;

  /// Builds one map card. Null keeps both, countries first.
  final WorldMapMode? only;

  @override
  Widget build(BuildContext context) {
    final count = exploration.countryCodes.length;
    final cells = exploration.cells.length;
    final countries = _WorldMapCard(
      title: 'Countries',
      info: [TextSpan(text: '$count')],
      mode: WorldMapMode.countries,
      exploration: exploration,
    );
    final explored = _WorldMapCard(
      title: 'Explorations',
      info: [
        TextSpan(
          text:
              '${formatGroupedInt(cells)} km² · ${formatExplorationPercent(cells)}',
        ),
      ],
      mode: WorldMapMode.cells,
      exploration: exploration,
    );
    if (only == WorldMapMode.countries) return countries;
    if (only == WorldMapMode.cells) return explored;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [countries, const SizedBox(height: 22), explored],
    );
  }
}

class _WorldMapCard extends StatelessWidget {
  const _WorldMapCard({
    required this.title,
    required this.info,
    required this.mode,
    required this.exploration,
  });

  final String title;
  final List<InlineSpan> info;
  final WorldMapMode mode;
  final ExplorationStats exploration;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1C) : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 16,
            offset: Offset.zero,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailSectionTitle(text: title, info: info),
              const SizedBox(height: 8),
              AspectRatio(
                aspectRatio: 1 / WorldMapFrame.heightOverWidth,
                child: WorldOverviewMap(
                  mode: mode,
                  visitedCodes: exploration.countryCodes,
                  cells: exploration.cells,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
