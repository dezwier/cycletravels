import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/detail_screen_style.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import 'surface_style.dart';

/// Distance share of each surface, as a pie and a percentage legend.
class SurfaceMixChart extends StatelessWidget {
  const SurfaceMixChart({
    super.key,
    required this.shares,
    this.loading = false,
    this.style = DetailChartStyle.parchment,
    this.framed = true,
    this.emptyLabel = 'Surface mix appears with the route',
  });

  static const double height = 168;

  final List<SurfaceShare> shares;
  final bool loading;
  final DetailChartStyle style;
  final bool framed;
  final String emptyLabel;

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
          ? _empty()
          : _chart(),
    );
  }

  Widget _empty() {
    final text = Center(
      child: Text(
        emptyLabel,
        textAlign: TextAlign.center,
        style: TextStyle(color: style.emptyText, fontSize: 12),
      ),
    );
    if (!framed) return text;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.emptyFill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: text,
    );
  }

  Widget _chart() {
    final total = shares.fold<double>(0, (sum, share) => sum + share.distanceM);
    final body = Padding(
      padding: framed
          ? const EdgeInsets.fromLTRB(8, 8, 12, 8)
          : EdgeInsets.zero,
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
                            style: TextStyle(
                              color: style.legend,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _percent(share, total),
                          style: TextStyle(
                            color: style.legendValue,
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
    );
    if (!framed) return body;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.cardFill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: style.cardBorder),
      ),
      child: body,
    );
  }

  static String _percent(SurfaceShare share, double total) {
    if (total <= 0) return '0%';
    final percent = (share.distanceM / total * 100).round();
    return '$percent%';
  }
}
