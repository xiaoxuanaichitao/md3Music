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
import '../../providers/local_listen_stats_provider.dart';
import 'listen_archive_rhythm.dart';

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
  final poster = _ArchivePoster(
    range: stats.selectedRange,
    date: stats.heatmap.cells.last.day,
    overview: stats.overview,
    persona: stats.persona,
    longest: stats.heatmap.longestStreakDays,
    hours: stats.hourlyPoints,
    track: stats.topTracks.firstOrNull,
    artist: stats.topArtists.firstOrNull,
  );
  return showDialog<void>(
    context: context,
    builder: (_) => ListenArchivePosterDialog(poster: poster),
  );
}

class ListenArchivePosterDialog extends StatefulWidget {
  const ListenArchivePosterDialog({super.key, required this.poster});

  final Widget poster;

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
        fileName: 'TaoTone_ListenArchive_$stamp.png',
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
    required this.range,
    required this.date,
    required this.overview,
    required this.persona,
    required this.longest,
    required this.hours,
    required this.track,
    required this.artist,
  });

  final LocalListenStatsRange range;
  final String date;
  final LocalOverview overview;
  final ListenPersona persona;
  final int longest;
  final List<LocalHourPoint> hours;
  final LocalTopEntry? track;
  final LocalTopEntry? artist;

  static const _peach = Color(0xFFFFB299);
  static const _pale = Color(0xFFE3D8F0);
  static const _ink = Color(0xFF24192F);

  @override
  Widget build(BuildContext context) {
    final rangeLabel = switch (range) {
      LocalListenStatsRange.week => '近 7 天听歌档案',
      LocalListenStatsRange.month => '近 30 天听歌档案',
      LocalListenStatsRange.year => '近 365 天听歌档案',
      LocalListenStatsRange.all => '全部听歌档案',
    };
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
                        Text(
                          rangeLabel,
                          style: const TextStyle(
                            color: _peach,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const Gap(AppSpacing.sm),
                        Text(
                          persona.title,
                          style: const TextStyle(
                            fontSize: 33,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Gap(AppSpacing.xs),
                        Text(
                          persona.subtitle,
                          style: const TextStyle(color: _pale),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Row(
                        children: [
                          _metric('累计听歌时长', archiveDuration(overview.playedMs)),
                          _metric('播放次数', '${overview.plays} 次'),
                          _metric('活跃天数', '${overview.activeDays} 天'),
                          _metric('最长连听天数', '$longest 天'),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                      Text(
                        archiveStreakScope(range),
                        style: const TextStyle(fontSize: 10, color: _pale),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _highlight('TOP 1  ·  歌曲', track, Icons.music_note_rounded),
                      const Gap(AppSpacing.sm),
                      _highlight('TOP 1  ·  艺人', artist, Icons.mic_none),
                    ],
                  ),
                  Column(
                    children: [
                      Row(
                        children: [
                          const Text(
                            '24h 听歌节律',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          Text(
                            '峰值 ${archiveHour(persona.peakHour)}',
                            style: const TextStyle(color: _peach),
                          ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                      ListenArchiveRhythm(
                        hours: hours,
                        peakHour: persona.peakHour,
                        compact: true,
                      ),
                    ],
                  ),
                  const Text(
                    '桃音 · 本地离线生成',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _pale, fontSize: 11, letterSpacing: 2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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

  Widget _highlight(String label, LocalTopEntry? entry, IconData icon) {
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
              entry?.key ?? '暂无记录',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Gap(AppSpacing.xs),
            Text(
              '${entry?.count ?? 0} 次播放',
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
