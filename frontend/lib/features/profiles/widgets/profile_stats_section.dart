import 'package:flutter/material.dart';

import '../../../core/themes/app_theme.dart';
import '../more_stats_sheet.dart';
import '../ride_stats.dart';
import 'profile_section_wrapper.dart';

enum StatsRange { thisYear, allTime }

class ProfileStatsSection extends StatefulWidget {
  const ProfileStatsSection({
    super.key,
    required this.stats,
    required this.cardColor,
    required this.textColor,
    required this.textSecondaryColor,
  });

  final RideStatsPayload stats;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;

  @override
  State<ProfileStatsSection> createState() => _ProfileStatsSectionState();
}

class _ProfileStatsSectionState extends State<ProfileStatsSection> {
  StatsRange _range = StatsRange.thisYear;

  RidePeriodStats get _period => _range == StatsRange.thisYear
      ? widget.stats.thisYear
      : widget.stats.allTime;

  @override
  Widget build(BuildContext context) {
    final period = _period;
    return ProfileSectionWrapper(
      title: 'Stats',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _rangeSwitch()),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: () =>
                    MoreStatsSheet.show(context, stats: widget.stats),
                icon: const Icon(Icons.insights, size: 18),
                label: const Text('More'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.darkGreen,
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.25,
            children: [
              _metric(
                Icons.route,
                'Trips',
                formatRideNumber(period.trips, decimals: 0),
              ),
              _metric(Icons.straighten, 'Distance', '${period.km.round()} km'),
              _metric(
                Icons.trending_up,
                'Elevation',
                formatRideElevation(period.elevationM),
              ),
              _metric(
                Icons.schedule,
                'Time',
                formatRideDuration(period.durationS),
              ),
              _metric(Icons.speed, 'Avg km/h', formatRideNumber(period.avgKmh)),
              _metric(
                Icons.calendar_month,
                'Days',
                formatRideNumber(period.days, decimals: 0),
              ),
              _metric(
                Icons.public,
                'Countries',
                formatRideNumber(period.countries, decimals: 0),
              ),
              _metric(Icons.map, 'Tiles', '—'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rangeSwitch() {
    final thisYear = _range == StatsRange.thisYear;
    TextStyle style(bool selected) => TextStyle(
      fontSize: 12,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      color: selected ? AppTheme.darkGreen : widget.textSecondaryColor,
    );

    return Row(
      children: [
        GestureDetector(
          onTap: () => setState(() => _range = StatsRange.thisYear),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('This year', style: style(thisYear)),
          ),
        ),
        Transform.scale(
          scale: 0.82,
          child: Switch.adaptive(
            value: !thisYear,
            onChanged: (allTime) {
              setState(() {
                _range = allTime ? StatsRange.allTime : StatsRange.thisYear;
              });
            },
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        GestureDetector(
          onTap: () => setState(() => _range = StatsRange.allTime),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('All time', style: style(!thisYear)),
          ),
        ),
      ],
    );
  }

  Widget _metric(IconData icon, String label, String value) {
    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      color: widget.cardColor,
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
                  color: widget.textColor,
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
                  color: widget.textSecondaryColor,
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
