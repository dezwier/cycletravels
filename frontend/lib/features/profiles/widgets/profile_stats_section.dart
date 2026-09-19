import 'package:flutter/material.dart';
import '../../../core/themes/app_theme.dart';
import 'profile_section_wrapper.dart';

class ProfileStatsSection extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;
  final String Function(dynamic) formatNumber;

  const ProfileStatsSection({
    super.key,
    required this.profile,
    required this.cardColor,
    required this.textColor,
    required this.textSecondaryColor,
    required this.formatNumber,
  });

  Widget _buildMetricCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: AppTheme.darkGreen,
              size: 22,
            ),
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

  @override
  Widget build(BuildContext context) {
    return ProfileSectionWrapper(
      title: 'Stats',
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.3,
        children: [
          _buildMetricCard(
            context,
            icon: Icons.route,
            label: 'Trips',
            value: formatNumber(profile['trips_done']),
          ),
          _buildMetricCard(
            context,
            icon: Icons.speed,
            label: 'Distance',
            value: '${formatNumber(profile['km_ridden'])} km',
          ),
          _buildMetricCard(
            context,
            icon: Icons.trending_up,
            label: 'Elevation',
            value: '${formatNumber(profile['elevation_done'])} m',
          ),
          _buildMetricCard(
            context,
            icon: Icons.public,
            label: 'Countries',
            value: formatNumber(profile['countries_done']),
          ),
          _buildMetricCard(
            context,
            icon: Icons.calendar_month,
            label: 'Days',
            value: formatNumber(profile['days_ridden']),
          ),
          _buildMetricCard(
            context,
            icon: Icons.map,
            label: 'Tiles',
            value: formatNumber(profile['tiles_done']),
          ),
        ],
      ),
    );
  }
}

