import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_dimens.dart';
import '../../providers/local_listen_stats_provider.dart';

String archiveStreakScope(LocalListenStatsRange range) => switch (range) {
      LocalListenStatsRange.week || LocalListenStatsRange.month =>
        '连听按近 84 天统计',
      LocalListenStatsRange.year || LocalListenStatsRange.all =>
        '连听按全部记录统计',
    };

String archiveHour(int hour) => "${hour.toString().padLeft(2, '0')}:00";

String archiveDuration(int ms) {
  if (ms <= 0) return '0 分钟';
  final h = ms ~/ 3600000;
  final m = (ms % 3600000) ~/ 60000;
  if (h > 0) return '${h}小时${m}分';
  if (m > 0) return '${m}分钟';
  return '${ms ~/ 1000} 秒';
}

/// 页面和导出海报共用同一刻度，每根柱子代表该小时的有效播放次数。
class ListenArchiveRhythm extends StatelessWidget {
  const ListenArchiveRhythm({
    super.key,
    required this.hours,
    required this.peakHour,
    this.compact = false,
  });

  final List<LocalHourPoint> hours;
  final int peakHour;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    assert(hours.length == 24);
    final cs = Theme.of(context).colorScheme;
    final color = compact ? const Color(0xFFFFB299) : cs.primary;
    final accent = compact ? const Color(0xFFFFE2A8) : cs.tertiary;
    final label = compact ? const Color(0xFFE3D8F0) : cs.onSurfaceVariant;
    final maxCount = math.max(1, hours[peakHour].count);
    final height = compact ? 44.0 : 76.0;

    Widget bar(LocalHourPoint point) {
      final value = point.count / maxCount;
      final column = Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: 4.0 + value * (height - 4.0),
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.full),
            color: point.count == 0
                ? label.withValues(alpha: 0.24)
                : point.hour == peakHour
                    ? accent
                    : color.withValues(alpha: 0.48 + 0.52 * value),
          ),
        ),
      );
      if (compact) return column;
      return Tooltip(
        message: '${archiveHour(point.hour)} · ${point.count} 次'
            ' · ${archiveDuration(point.playedMs)}',
        child: column,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height,
          child: Row(
            children: [
              for (final point in hours) Expanded(child: bar(point)),
            ],
          ),
        ),
        const Gap(AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final time in const ['00:00', '06:00', '12:00', '18:00', '24:00'])
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(time, style: TextStyle(fontSize: 11, color: label)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
