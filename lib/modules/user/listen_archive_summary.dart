import 'dart:math' as math;

/// 本地小时和自然日汇总。由 Provider 一并导出，计算层不依赖 Flutter 或数据库。
class LocalHourPoint {
  const LocalHourPoint({
    required this.hour,
    required this.count,
    required this.playedMs,
  });

  final int hour;
  final int count;
  final int playedMs;
}

class LocalDayPoint {
  const LocalDayPoint({
    required this.day,
    required this.count,
    required this.playedMs,
  });

  /// SQLite 返回的本地日历日期 YYYY-MM-DD。
  final String day;
  final int count;
  final int playedMs;
}

/// percentage 按播放次数计算，范围为 0..100。
typedef ListenPeriod = ({int count, double percentage});

class ListenPersona {
  const ListenPersona({
    required this.title,
    required this.subtitle,
    required this.peakHour,
    required this.morning,
    required this.afternoon,
    required this.evening,
    required this.night,
  });

  final String title;
  final String subtitle;
  final int peakHour;
  final ListenPeriod morning;
  final ListenPeriod afternoon;
  final ListenPeriod evening;
  final ListenPeriod night;
}

/// 以次数最多的小时为峰值（并列取较早者）。单一时段独占首位且
/// 占比至少 40% 才赋予时段画像，避免分布接近时被轻微波动主导。
ListenPersona buildListenPersona(List<LocalHourPoint> hours) {
  final counts = List<int>.filled(24, 0);
  for (final point in hours) {
    counts[point.hour] += point.count;
  }
  final periods = List<int>.filled(4, 0);
  var peakHour = 0;
  var total = 0;
  for (var hour = 0; hour < 24; hour++) {
    if (counts[hour] > counts[peakHour]) peakHour = hour;
    final index = switch (hour) {
      >= 5 && <= 10 => 0,
      >= 11 && <= 16 => 1,
      >= 17 && <= 21 => 2,
      _ => 3,
    };
    periods[index] += counts[hour];
    total += counts[hour];
  }
  ListenPeriod bucket(int count) => (
        count: count,
        percentage: total == 0 ? 0.0 : count * 100 / total,
      );

  final (title, subtitle) = _periodPersona(periods, total);
  return ListenPersona(
    title: title,
    subtitle: subtitle,
    peakHour: peakHour,
    morning: bucket(periods[0]),
    afternoon: bucket(periods[1]),
    evening: bucket(periods[2]),
    night: bucket(periods[3]),
  );
}

/// 云端只有四个六小时段，按凌晨、上午、下午、夜晚排列。
/// 仅复用画像判定和文案，不从时段推算具体的峰值小时。
(String, String) buildCloudListenPersona({
  required bool historyTimeAvailable,
  required List<int> timeBuckets,
  int? grade,
}) {
  if (historyTimeAvailable && timeBuckets.length == 4) {
    final total = timeBuckets.fold<int>(0, (sum, count) => sum + count);
    if (total > 0) {
      final [night, morning, afternoon, evening] = timeBuckets;
      return _periodPersona([morning, afternoon, evening, night], total);
    }
  }
  return (
    grade == null ? '云端乐迷' : 'LV.$grade 云端乐迷',
    '每一次重逢，都藏在熟悉的旋律里',
  );
}

(String, String) _periodPersona(List<int> periods, int total) {
  final best = periods.reduce(math.max);
  final dominant = best * 100 >= total * 40 &&
      periods.indexOf(best) == periods.lastIndexOf(best);
  return switch (dominant ? periods.indexOf(best) : -1) {
    0 => ('晨间唤醒师', '把第一缕晨光，调成喜欢的旋律'),
    1 => ('午后节拍控', '午后的光，正好落在节拍上'),
    2 => ('暮色漫步者', '沿着晚风，把归途听成一首歌'),
    3 => ('深夜吟游者', '城市睡去，耳机里的星河才亮起'),
    _ => ('全天候乐迷', '从日出到星落，随时都有好歌相伴'),
  };
}

/// 云端总览和海报共用账号累计时长（秒）。
String cloudArchiveDuration(int seconds) {
  if (seconds <= 0) return '0 分钟';
  final d = seconds ~/ 86400;
  final h = (seconds % 86400) ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (d > 0) return '${d}天${h}小时';
  if (h > 0) return '${h}小时${m}分';
  return '$m 分钟';
}

typedef ListenHeatmapCell = ({
  String day,
  int count,
  int playedMs,
  int level,
});

class ListenHeatmapData {
  const ListenHeatmapData({
    required this.cells,
    required this.activeDaysInWindow,
    required this.currentStreakDays,
    required this.longestStreakDays,
  });

  /// 按日期升序，每七格一列，最后一格为今天。
  final List<ListenHeatmapCell> cells;
  final int activeDaysInWindow;
  final int currentStreakDays;
  final int longestStreakDays;
}

/// 用 UTC 表示本地日历的年月日，避免夏令时切换产生 23/25 小时的日期差。
/// 连听统计覆盖所有已提供的历史。今天尚未听歌时，保留截至昨天的连听。
ListenHeatmapData buildListenHeatmap(
  List<LocalDayPoint> days, {
  DateTime? now,
  int weeks = 12,
}) {
  if (weeks < 1) throw ArgumentError.value(weeks, 'weeks');
  final date = now ?? DateTime.now();
  final today = DateTime.utc(date.year, date.month, date.day);
  final length = weeks * 7;
  final activity = <int, ({int count, int playedMs})>{};
  var active = 0;
  var maxCount = 0;
  for (final point in days) {
    if (point.count <= 0) continue;
    final day = DateTime.tryParse('${point.day}T00:00:00Z');
    if (day == null || day.isAfter(today)) continue;
    final ago = today.difference(day).inDays;
    final previous = activity[ago];
    final count = point.count + (previous?.count ?? 0);
    activity[ago] = (
      count: count,
      playedMs: point.playedMs + (previous?.playedMs ?? 0),
    );
    if (ago < length) {
      if (previous == null) active++;
      maxCount = math.max(maxCount, count);
    }
  }

  // 只从每段的最近一天向前数，乱序输入也只遍历每个活跃日一次。
  var current = 0;
  var longest = 0;
  for (final ago in activity.keys) {
    if (activity.containsKey(ago - 1)) continue;
    var run = 1;
    while (activity.containsKey(ago + run)) {
      run++;
    }
    if (ago <= 1) current = run;
    longest = math.max(longest, run);
  }

  final cells = <ListenHeatmapCell>[];
  for (var ago = length - 1; ago >= 0; ago--) {
    final day = today.subtract(Duration(days: ago));
    final point = activity[ago];
    final count = point?.count ?? 0;
    cells.add((
      day: day.toIso8601String().substring(0, 10),
      count: count,
      playedMs: point?.playedMs ?? 0,
      // 非空日按窗口内最高播放次数等分四档。
      level: count == 0 ? 0 : (count * 4 / maxCount).ceil(),
    ));
  }
  return ListenHeatmapData(
    cells: List.unmodifiable(cells),
    activeDaysInWindow: active,
    currentStreakDays: current,
    longestStreakDays: longest,
  );
}
