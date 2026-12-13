import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/modules/user/listen_archive_summary.dart';

void main() {
  LocalHourPoint hour(int h, int count) =>
      LocalHourPoint(hour: h, count: count, playedMs: count * 120000);

  group('听歌画像', () {
    for (final (title, start, end) in const [
      ('晨间唤醒师', 5, 10),
      ('午后节拍控', 11, 16),
      ('暮色漫步者', 17, 21),
      ('深夜吟游者', 22, 4),
    ]) {
      test('$title 包含时段两端，画像按时段总和，峰值按单小时', () {
        final other = (end + 1) % 24;
        final persona = buildListenPersona([
          hour(start, 3),
          hour(end, 3),
          hour(other, 4),
        ]);
        expect(persona.title, title);
        expect(persona.subtitle, isNotEmpty);
        expect(persona.peakHour, other);
      });
    }

    test('深夜跨午夜，按有效播放次数计算四个占比', () {
      final persona = buildListenPersona([
        hour(23, 3), hour(0, 1), hour(2, 1),
        hour(9, 2), hour(12, 1), hour(18, 2),
      ]);
      expect(persona.title, '深夜吟游者');
      expect(persona.peakHour, 23);
      expect(persona.morning, (count: 2, percentage: 20.0));
      expect(persona.afternoon, (count: 1, percentage: 10.0));
      expect(persona.evening, (count: 2, percentage: 20.0));
      expect(persona.night, (count: 5, percentage: 50.0));
    });

    test('均衡分布、并列和无数据，最高小时并列取最早', () {
      final balanced = buildListenPersona([
        for (var h = 0; h < 24; h++) hour(h, 1),
      ]);
      expect(balanced.title, '全天候乐迷');
      expect(balanced.night.percentage, closeTo(700 / 24, 1e-8));
      final tie = buildListenPersona([hour(22, 4), hour(5, 4)]);
      expect(tie.title, '全天候乐迷');
      expect(tie.peakHour, 5);
      final empty = buildListenPersona([]);
      expect(empty.peakHour, 0);
      expect(empty.night.percentage, 0);
      expect(empty.title, '全天候乐迷');
    });

    test('同一小时可合并，独占 40% 时归入该时段', () {
      final persona = buildListenPersona([
        hour(7, 2), hour(7, 2), hour(12, 3), hour(18, 3),
      ]);
      expect(persona.title, '晨间唤醒师');
      expect(persona.peakHour, 7);
      expect(persona.morning.count, 4);
    });
  });

  group('云端听歌画像', () {
    for (final (index, title) in const [
      (0, '深夜吟游者'),
      (1, '晨间唤醒师'),
      (2, '午后节拍控'),
      (3, '暮色漫步者'),
    ]) {
      test('云端第 $index 段独占 40% 时为$title', () {
        final (name, subtitle) = buildCloudListenPersona(
          historyTimeAvailable: true,
          timeBuckets: [2, 2, 2, 2]..[index] = 4,
          grade: 8,
        );
        expect(name, title);
        expect(subtitle, isNotEmpty);
      });
    }

    test('时段并列或占比不足时为全天候乐迷', () {
      for (final buckets in const [[4, 4, 1, 1], [4, 3, 3, 3]]) {
        final persona = buildCloudListenPersona(
          historyTimeAvailable: true,
          timeBuckets: buckets,
        );
        expect(persona.$1, '全天候乐迷');
      }
    });

    test('无时间戳时忽略时段，空数据和不完整时段不推测画像', () {
      final fallback = buildCloudListenPersona(
        historyTimeAvailable: false,
        timeBuckets: const [9, 0, 0, 0],
        grade: 8,
      );
      expect(fallback.$1, 'LV.8 云端乐迷');
      expect(fallback.$2, isNotEmpty);
      for (final buckets in const <List<int>>[[], [1], [0, 0, 0, 0]]) {
        final persona = buildCloudListenPersona(
          historyTimeAvailable: true,
          timeBuckets: buckets,
        );
        expect(persona.$1, '云端乐迷');
      }
    });
  });

  group('听歌热力图', () {
    final now = DateTime(2024, 3, 11, 18);
    LocalDayPoint day(int ago, [int count = 1]) {
      final date = DateTime.utc(now.year, now.month, now.day - ago);
      return LocalDayPoint(
        day: date.toIso8601String().substring(0, 10),
        count: count,
        playedMs: count * 30000,
      );
    }

    test('84 个自然日跨年、闰日和夏令时，窗外极值不影响五档颜色', () {
      final data = buildListenHeatmap([
        day(0, 4), day(1, 3), day(2, 2), day(3), day(83), day(84, 999),
      ], now: now);
      expect(data.cells, hasLength(84));
      expect(data.cells.first.day, '2023-12-19');
      expect(data.cells.last.day, '2024-03-11');
      expect(data.cells[72].day, '2024-02-29');
      expect(data.cells.map((c) => c.day).toSet(), hasLength(84));
      expect(data.cells.skip(79).map((c) => c.level), [0, 1, 2, 3, 4]);
      expect(data.cells.last.playedMs, 120000);
      expect(data.activeDaysInWindow, 5);
      expect(data.currentStreakDays, 4);
      expect(data.longestStreakDays, 4);
    });

    test('今天尚未播放时保留截至昨天的连听，历史最长可在图外', () {
      final data = buildListenHeatmap([
        day(3), day(1), day(2), day(0, 0),
        for (var i = 90; i < 98; i++) day(i),
      ], now: now);
      expect(data.cells.last.level, 0);
      expect(data.currentStreakDays, 3);
      expect(data.longestStreakDays, 8);
      expect(data.activeDaysInWindow, 3);
    });

    test('今天和昨天都没有播放则中断，未来日期不计入', () {
      final data = buildListenHeatmap([
        day(2), day(3), day(5), day(-1),
      ], now: now);
      expect(data.currentStreakDays, 0);
      expect(data.longestStreakDays, 2);
      expect(data.activeDaysInWindow, 3);
    });

    test('多条同日数据合计，当前连听可跨越整个可视窗口', () {
      final data = buildListenHeatmap([
        day(0, 2),
        for (var i = 0; i < 100; i++) day(i),
      ], now: now);
      expect(data.cells.last.count, 3);
      expect(data.cells.last.playedMs, 90000);
      expect(data.activeDaysInWindow, 84);
      expect(data.currentStreakDays, 100);
      expect(data.longestStreakDays, 100);
    });

    test('空数据补零，自定义周数和单日连听', () {
      final empty = buildListenHeatmap([], now: now);
      expect(empty.cells, hasLength(84));
      expect(empty.cells.every((c) => c.level == 0 && c.playedMs == 0), isTrue);
      expect(empty.activeDaysInWindow, 0);
      expect(empty.currentStreakDays, 0);
      expect(empty.longestStreakDays, 0);
      final single = buildListenHeatmap([day(0)], now: now, weeks: 1);
      expect(single.cells, hasLength(7));
      expect(single.currentStreakDays, 1);
      expect(single.longestStreakDays, 1);
      expect(() => buildListenHeatmap([], weeks: 0), throwsArgumentError);
    });
  });
}
