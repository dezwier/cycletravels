import 'package:flutter/material.dart';

import '../../../core/themes/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../rides/ride_stat_metric_card.dart';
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
    this.loading = false,
  });

  final RideStatsPayload stats;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;
  final bool loading;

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
      child: RidePeriodStatsGrid(
        period: period,
        cardColor: widget.cardColor,
        textColor: widget.textColor,
        textSecondaryColor: widget.textSecondaryColor,
        showDays: false,
        loading: widget.loading,
        trailing: _rangeCard(context),
      ),
    );
  }

  Widget _rangeCard(BuildContext context) {
    final thisYear = _range == StatsRange.thisYear;
    return AppCard(
      color: widget.cardColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              thisYear ? 'This year' : 'All time',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.textColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(
              height: 32,
              child: FittedBox(
                fit: BoxFit.contain,
                child: Switch.adaptive(
                  value: !thisYear,
                  onChanged: (allTime) {
                    setState(() {
                      _range = allTime
                          ? StatsRange.allTime
                          : StatsRange.thisYear;
                    });
                  },
                  activeTrackColor: AppTheme.darkGreen,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  MoreStatsSheet.show(context, stats: widget.stats),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.darkGreen,
                backgroundColor: AppTheme.darkGreen.withValues(alpha: 0.12),
                minimumSize: const Size(0, 26),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('More'),
            ),
          ],
        ),
      ),
    );
  }
}
