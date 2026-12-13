import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dpad/dpad.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

import '../../core/build_flags.dart';
import '../../core/services/image_gallery_saver.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/utils/app_toast.dart';
import '../../providers/listen_stats_provider.dart';
import '../../providers/local_listen_stats_provider.dart';
import '../../services/kugou_api/kugou_models.dart';
import 'listen_archive_rhythm.dart';
import 'listen_archive_summary.dart' show buildCloudListenPersona, cloudArchiveDuration;

/// 单独截取海报，编码完成就释放像素缓冲，不让图片驻留到文件写完。
Future<Uint8List> captureListenArchivePng(RenderRepaintBoundary boundary) async {
  final image = await boundary.toImage(pixelRatio: 3.0);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const ImageSaveException('海报编码失败，请重试');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

/// 打开时固定一份快照，预览和导出不受背后页面刷新或切换范围影响。
Future<void> showListenArchivePosterDialog(
  BuildContext context,
  LocalListenStatsProvider stats,
) {
  final range = stats.selectedRange;
  final overview = stats.overview;
  final persona = stats.persona;
  final heatmap = stats.heatmap;
  final track = stats.topTracks.firstOrNull;
  final artist = stats.topArtists.firstOrNull;
  final poster = _ArchivePoster(
    label: switch (range) {
      LocalListenStatsRange.week => '近 7 天听歌档案',
      LocalListenStatsRange.month => '近 30 天听歌档案',
      LocalListenStatsRange.year => '近 365 天听歌档案',
      LocalListenStatsRange.all => '全部听歌档案',
    },
    date: heatmap.cells.last.day,
    title: persona.title,
    subtitle: persona.subtitle,
    metrics: [
      ('累计听歌时长', archiveDuration(overview.playedMs)),
      ('播放次数', '${overview.plays} 次'),
      ('活跃天数', '${overview.activeDays} 天'),
      ('最长连听天数', '${heatmap.longestStreakDays} 天'),
    ],
    note: archiveStreakScope(range),
    track: (track?.key, track?.count),
    artist: (artist?.key, artist?.count),
    detail: _ArchivePoster._localRhythm(stats.hourlyPoints, persona.peakHour),
    footer: '桃音 · 本地离线生成',
  );
  return showDialog<void>(
    context: context,
    builder: (_) => ListenArchivePosterDialog(poster: poster),
  );
}

Future<void> showCloudListenArchivePosterDialog(
  BuildContext context, {
  required ListenStatsAggregate aggregate,
  KugouGradeInfo? grade,
  String? nickname,
}) {
  final level = grade?.pGrade;
  final (title, subtitle) = buildCloudListenPersona(
    historyTimeAvailable: aggregate.historyTimeAvailable,
    timeBuckets: aggregate.timeBuckets,
    grade: level,
  );
  final track = aggregate.topSongs.firstOrNull;
  final artist = aggregate.topArtists.firstOrNull;
  final poster = _ArchivePoster(
    label: '云端听歌档案',
    nickname: nickname?.trim(),
    date: DateTime.now().toIso8601String().substring(0, 10),
    title: title,
    subtitle: subtitle,
    metrics: [
      ('累计听歌', cloudArchiveDuration(grade?.dSec ?? grade?.duration ?? 0)),
      ('听歌等级', level == null ? '${aggregate.totalSongCount} 首上榜' : 'LV.$level'),
      ('本周播放', '${aggregate.weekTotalPlays} 次'),
      ('累计播放', '${aggregate.totalPlays} 次'),
    ],
    track: (track?.song.displayName, track?.playCount),
    artist: (artist?.name, artist?.plays),
    detail: _ArchivePoster._cloudDetail(aggregate),
    footer: '桃音 · 云端数据生成',
  );
  return showDialog<void>(
    context: context,
    builder: (_) => ListenArchivePosterDialog(
      poster: poster,
      fileNamePrefix: 'TaoTone_CloudArchive',
    ),
  );
}

class ListenArchivePosterDialog extends StatefulWidget {
  const ListenArchivePosterDialog({
    super.key,
    required this.poster,
    this.fileNamePrefix = 'TaoTone_ListenArchive',
  });

  final Widget poster;
  final String fileNamePrefix;

  @override
  State<ListenArchivePosterDialog> createState() =>
      _ListenArchivePosterDialogState();
}

class _ListenArchivePosterDialogState extends State<ListenArchivePosterDialog> {
  final _posterKey = GlobalKey();
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = _posterKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || !boundary.hasSize) {
        throw const ImageSaveException('预览尚未就绪，请稍后再试');
      }
      final bytes = await captureListenArchivePng(boundary);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await ImageGallerySaver.saveBytesToGallery(
        bytes,
        fileName: '${widget.fileNamePrefix}_$stamp.png',
      );
      showToast(defaultTargetPlatform == TargetPlatform.windows
          ? '海报已保存到 Pictures/桃音'
          : '海报已保存到相册');
    } on ImageSaveException catch (e) {
      showToast('保存失败：${e.message}');
    } catch (e) {
      debugPrint('[ListenArchive] 保存海报失败：$e');
      showToast('海报保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    // 缩放只影响预览，边界内始终为 360 × 540 逻辑像素。
    final preview = ClipRRect(
      borderRadius: AppRadius.lgAll,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RepaintBoundary(
          key: _posterKey,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.noScaling,
            ),
            child: widget.poster,
          ),
        ),
      ),
    );
    final closeButton = TextButton(onPressed: close, child: const Text('关闭'));
    final saveButton = FilledButton.icon(
      onPressed: _saving ? null : _save,
      icon: _saving
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.save_alt_rounded, size: 18),
      label: Text(_saving ? '正在保存…' : '保存海报到相册'),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                // 电视直接适配可用高度，遥控器无需滚动预览。
                child: kTvBuild ? preview : SingleChildScrollView(child: preview),
              ),
              const Gap(AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  if (kTvBuild)
                    DpadFocusable(
                      debugLabel: 'listen-archive/close',
                      onSelect: close,
                      child: closeButton,
                    )
                  else
                    closeButton,
                  if (kTvBuild)
                    DpadFocusable(
                      debugLabel: 'listen-archive/save',
                      onSelect: _save,
                      child: saveButton,
                    )
                  else
                    saveButton,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchivePoster extends StatelessWidget {
  const _ArchivePoster({
    required this.label,
    this.nickname,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.metrics,
    this.note,
    required this.track,
    required this.artist,
    required this.detail,
    required this.footer,
  });

  final String label;
  final String? nickname;
  final String date;
  final String title;
  final String subtitle;
  final List<(String, String)> metrics;
  final String? note;
  final (String?, int?) track;
  final (String?, int?) artist;
  final Widget detail;
  final String footer;

  static const _peach = Color(0xFFFFB299);
  static const _pale = Color(0xFFE3D8F0);
  static const _ink = Color(0xFF24192F);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      height: 540,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF793D55), Color(0xFF342242), _ink],
          stops: [0, 0.44, 1],
        ),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: Stack(
          children: [
            const Positioned(
              top: 59,
              right: -35,
              child: _Vinyl(),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _peach,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Text(
                          '桃音 TaoTone',
                          style: TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        date.replaceAll('-', '.'),
                        style: const TextStyle(color: _pale),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 80),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                color: _peach,
                                letterSpacing: 1.4,
                              ),
                            ),
                            if (nickname?.isNotEmpty ?? false) ...[
                              const Text('  ·  '),
                              Expanded(child: Text(nickname!)),
                            ],
                          ],
                        ),
                        const Gap(AppSpacing.sm),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 33,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const Gap(AppSpacing.xs),
                        Text(
                          subtitle,
                          style: const TextStyle(color: _pale),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Row(
                        children: [
                          for (final (name, value) in metrics)
                            _metric(name, value),
                        ],
                      ),
                      if (note != null) ...[
                        const Gap(AppSpacing.sm),
                        Text(
                          note!,
                          style: const TextStyle(fontSize: 10, color: _pale),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    children: [
                      _highlight('TOP 1 · 歌曲', track, Icons.music_note_rounded),
                      const Gap(AppSpacing.sm),
                      _highlight('TOP 1 · 艺人', artist, Icons.mic_none),
                    ],
                  ),
                  detail,
                  Text(
                    footer,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _pale,
                      fontSize: 11,
                      letterSpacing: 2,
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

  static Widget _localRhythm(List<LocalHourPoint> hours, int peakHour) {
    return Column(
      children: [
        Row(
          children: [
            const Text(
              '24h 听歌节律',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text(
              '峰值 ${archiveHour(peakHour)}',
              style: const TextStyle(color: _peach),
            ),
          ],
        ),
        const Gap(AppSpacing.sm),
        ListenArchiveRhythm(hours: hours, peakHour: peakHour, compact: true),
      ],
    );
  }

  static Widget _cloudDetail(ListenStatsAggregate aggregate) {
    if (aggregate.historyTimeAvailable) {
      final days = aggregate.last7Days;
      if (days.length == 7 && days.any((day) => day.plays > 0)) {
        return _cloudRhythm(
          '近 7 天听歌节律',
          [for (final point in days) '${point.day.month}/${point.day.day}'],
          [for (final point in days) point.plays],
        );
      }
      final buckets = aggregate.timeBuckets;
      if (buckets.length == 4 && buckets.any((count) => count > 0)) {
        return _cloudRhythm(
          '时段听歌节律',
          const ['凌晨', '上午', '下午', '夜晚'],
          buckets,
        );
      }
    }
    final album = aggregate.topAlbum;
    if (album != null) {
      return Row(
        children: [
          _highlight(
            'TOP 1 · 专辑',
            (album.name, album.plays),
            Icons.album_outlined,
          ),
        ],
      );
    }
    return const Text(
      '下一首歌，留给下次相遇。',
      textAlign: TextAlign.center,
      style: TextStyle(color: _pale, letterSpacing: 1.4),
    );
  }

  static Widget _cloudRhythm(
    String title,
    List<String> labels,
    List<int> counts,
  ) {
    // 时间维度统计历史条数，不能与排行榜的累计播放次数混用。
    final peak = counts.reduce(math.max);
    return Column(
      children: [
        Row(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            Text('峰值 $peak 条记录', style: const TextStyle(color: _peach)),
          ],
        ),
        const Gap(AppSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, count) in counts.indexed)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 4.0 + 40 * count / peak,
                      width: 22,
                      decoration: BoxDecoration(
                        borderRadius: AppRadius.smAll,
                        color: count == peak
                            ? const Color(0xFFFFE2A8)
                            : count == 0
                                ? _pale.withValues(alpha: 0.24)
                                : _peach,
                      ),
                    ),
                    const Gap(AppSpacing.xs),
                    Text(
                      labels[i],
                      style: const TextStyle(color: _pale, fontSize: 11),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _metric(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          const Gap(AppSpacing.xs),
          Text(label, style: const TextStyle(fontSize: 11, color: _pale)),
        ],
      ),
    );
  }

  static Widget _highlight(String label, (String?, int?) entry, IconData icon) {
    final (name, plays) = entry;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: const Color(0x1FFFFFFF),
          border: Border.all(color: const Color(0x33FFFFFF)),
          borderRadius: AppRadius.lgAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _peach, size: 16),
                const Gap(AppSpacing.xs),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(color: _peach, fontSize: 11),
                  ),
                ),
              ],
            ),
            const Gap(AppSpacing.sm),
            Text(
              name == null || name.trim().isEmpty ? '暂无记录' : name,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Gap(AppSpacing.xs),
            Text(
              plays == null ? '—' : '$plays 次播放',
              style: const TextStyle(color: _pale),
            ),
          ],
        ),
      ),
    );
  }
}

/// 静态唱片纹理，完全由矢量圆环绘制，无封面下载或外部资源。
class _Vinyl extends StatelessWidget {
  const _Vinyl();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      height: 140,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          colors: [
            Color(0xFF181324), Color(0xFF67435E), Color(0xFF181324),
            Color(0xFF181324), Color(0xFF67435E), Color(0xFF181324),
          ],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var size = 64.0; size <= 140; size += 8)
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x25FFFFFF)),
              ),
            ),
          const CircleAvatar(
            radius: 26,
            backgroundColor: _ArchivePoster._peach,
            child: Icon(Icons.graphic_eq_rounded, color: _ArchivePoster._ink),
          ),
        ],
      ),
    );
  }
}
