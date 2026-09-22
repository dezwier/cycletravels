import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../../theme/map_chrome_theme.dart';
import 'surface_style.dart';

/// Distance share of each surface, as a pie and a percentage legend.
class SurfaceMixChart extends StatelessWidget {
  const SurfaceMixChart({
    super.key,
    required this.shares,
    this.loading = false,
  });

  static const double height = 168;

  final List<SurfaceShare> shares;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: loading
          ? const PulsePlaceholder.image(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            )
          : shares.isEmpty
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: MapChromeTheme.parchmentEdge.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Text(
                  'Surface mix appears with the route',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: MapChromeTheme.labelMuted,
                    fontSize: 12,
                  ),
                ),
              ),
            )
          : _chart(),
    );
  }

  Widget _chart() {
    final total = shares.fold<double>(0, (sum, share) => sum + share.distanceM);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: MapChromeTheme.leather.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MapChromeTheme.parchmentEdge),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        child: Row(
          children: [
            SizedBox(
              width: 132,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 28,
                  startDegreeOffset: -90,
                  sections: [
                    for (final share in shares)
                      PieChartSectionData(
                        value: share.distanceM <= 0 ? 0.01 : share.distanceM,
                        color: SurfaceStyle.color(share.surface),
                        radius: 36,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final share in shares)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: SurfaceStyle.color(share.surface),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              SurfaceStyle.label(share.surface),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: MapChromeTheme.brownText,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            _percent(share, total),
                            style: const TextStyle(
                              color: MapChromeTheme.leather,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _percent(SurfaceShare share, double total) {
    if (total <= 0) return '0%';
    final percent = (share.distanceM / total * 100).round();
    return '$percent%';
  }
}
