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
      child: RidePeriodStatsGrid(
        period: period,
        cardColor: widget.cardColor,
        textColor: widget.textColor,
        textSecondaryColor: widget.textSecondaryColor,
        showDays: false,
        trailing: _rangeCard(context),
      ),
    );
  }

  Widget _rangeCard(BuildContext context) {
    final thisYear = _range == StatsRange.thisYear;
    return AppCard(
      color: widget.cardColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            InkWell(
              onTap: () {
                setState(() {
                  _range = thisYear ? StatsRange.allTime : StatsRange.thisYear;
                });
              },
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.swap_horiz,
                      size: 18,
                      color: AppTheme.darkGreen,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        thisYear ? 'This year' : 'All time',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () =>
                  MoreStatsSheet.show(context, stats: widget.stats),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.darkGreen,
                side: const BorderSide(color: AppTheme.darkGreen),
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: const Size(64, 30),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 13,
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
