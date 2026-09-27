import 'package:flutter/material.dart';

import 'ride_stats.dart';
import 'widgets/cumulative_km_chart.dart';
import 'widgets/profile_world_section.dart';
import 'widgets/ride_heatmap.dart';

class MoreStatsSheet extends StatelessWidget {
  const MoreStatsSheet({super.key, required this.stats});

  final RideStatsPayload stats;

  static Future<void> show(
    BuildContext context, {
    required RideStatsPayload stats,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => MoreStatsSheet(stats: stats),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1C) : Colors.white;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ride stats',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Kilometres by year',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.25 : 0.06,
                            ),
                            blurRadius: 16,
                            offset: Offset.zero,
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                      child: CumulativeKmChart(charts: stats.charts),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Activity',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.25 : 0.06,
                            ),
                            blurRadius: 16,
                            offset: Offset.zero,
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      child: RideHeatmap(
                        series: stats.charts.years,
                        heatmaps: stats.charts.heatmaps,
                      ),
                    ),
                    const SizedBox(height: 22),
                    ProfileWorldSections(exploration: stats.exploration),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
