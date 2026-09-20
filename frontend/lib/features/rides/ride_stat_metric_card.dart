import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../profiles/ride_stats.dart';

class RideStatMetricCard extends StatelessWidget {
  const RideStatMetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.cardColor,
    required this.textColor,
    required this.textSecondaryColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppTheme.darkGreen, size: 22),
            const SizedBox(height: 4),
            Flexible(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: textSecondaryColor,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RidePeriodStatsGrid extends StatelessWidget {
  const RidePeriodStatsGrid({
    super.key,
    required this.period,
    required this.cardColor,
    required this.textColor,
    required this.textSecondaryColor,
    this.includeExtended = false,
  });

  final RidePeriodStats period;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;
  final bool includeExtended;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      RideStatMetricCard(
        icon: Icons.route,
        label: 'Trips',
        value: formatRideNumber(period.trips, decimals: 0),
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      RideStatMetricCard(
        icon: Icons.straighten,
        label: 'Distance',
        value: '${period.km.round()} km',
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      RideStatMetricCard(
        icon: Icons.trending_up,
        label: 'Elevation',
        value: formatRideElevation(period.elevationM),
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      RideStatMetricCard(
        icon: Icons.schedule,
        label: 'Time',
        value: formatRideDuration(period.durationS),
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      RideStatMetricCard(
        icon: Icons.speed,
        label: 'Avg km/h',
        value: formatRideNumber(period.avgKmh),
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      RideStatMetricCard(
        icon: Icons.calendar_month,
        label: 'Days',
        value: formatRideNumber(period.days, decimals: 0),
        cardColor: cardColor,
        textColor: textColor,
        textSecondaryColor: textSecondaryColor,
      ),
      if (includeExtended) ...[
        RideStatMetricCard(
          icon: Icons.public,
          label: 'Countries',
          value: formatRideNumber(period.countries, decimals: 0),
          cardColor: cardColor,
          textColor: textColor,
          textSecondaryColor: textSecondaryColor,
        ),
        RideStatMetricCard(
          icon: Icons.map,
          label: 'Tiles',
          value: '—',
          cardColor: cardColor,
          textColor: textColor,
          textSecondaryColor: textSecondaryColor,
        ),
      ],
    ];

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      childAspectRatio: 1.25,
      children: cards,
    );
  }
}
