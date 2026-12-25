import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/layout/page_layout.dart';
import '../../core/services/audio_micro_cache_service.dart';
import '../../core/utils/app_toast.dart';
import '../../providers/player_provider.dart';
import '../../widgets/glass/glass_dialog.dart';
import '../../widgets/scroll_aware_app_bar.dart';
import '../../widgets/smart_artwork_image.dart';
import '../../widgets/studio_motion/studio_motion.dart';
import '../player/secondary_mini_player.dart';

enum _Sort {
  recent('最近播放'),
  frequent('常听优先'),
  size('体积最大');

  const _Sort(this.label);
  final String label;

  int compare(CachedAudioEntry a, CachedAudioEntry b) {
    final result = switch (this) {
      recent => 0,
      frequent => b.playCount.compareTo(a.playCount),
      size => b.sizeBytes.compareTo(a.sizeBytes),
    };
    return result != 0 ? result : b.lastAccessedMs.compareTo(a.lastAccessedMs);
  }
}

class CachedAudioPage extends StatefulWidget {
  const CachedAudioPage({super.key, this.service});

  final AudioMicroCacheService? service;

  @override
  State<CachedAudioPage> createState() => _CachedAudioPageState();
}

class _CachedAudioPageState extends State<CachedAudioPage> {
  AudioMicroCacheService get _service =>
      widget.service ?? AudioMicroCacheService.instance;
  _Sort _sort = _Sort.recent;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CachedAudioPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) _load();
  }

  Future<void> _load() async {
    try {
      await _service.init();
    } catch (_) {
      if (mounted) showToast('读取音频缓存失败');
    }
  }

  Future<void> _clear() async {
    final service = _service;
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '清理音频缓存',
      content: '清理后，重听这些歌曲需要重新联网。确定清理吗？',
      confirmText: '清理',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    try {
      await service.clearCache();
      if (mounted) showToast('已清理音频缓存');
    } catch (_) {
      if (mounted) showToast('部分音频缓存清理失败，请稍后重试');
    }
  }

  Future<void> _delete(CachedAudioEntry entry) async {
    final removed = await _service.deleteEntry(entry.hash, entry.quality);
    if (mounted) showToast(removed ? '已删除缓存' : '删除失败，请稍后重试');
  }

  void _play(List<CachedAudioEntry> entries, int index) {
    final songs = [for (final entry in entries) entry.toOfflineSong()];
    context.read<PlayerProvider?>()?.playPlaylist(songs, index);
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final entries = service.cachedEntries.toList();
        if (_sort != _Sort.recent) entries.sort(_sort.compare);
        final body = ContentWidth(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
            itemCount: entries.isEmpty ? 2 : entries.length + 1,
            separatorBuilder: (_, index) => index == 0
                ? const SizedBox(height: 8)
                : const Divider(height: 1, indent: 60),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Builder(
                  builder: (context) => _summary(context, entries),
                );
              }
              if (entries.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(
                        Icons.music_off_outlined,
                        size: 48,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '暂无已缓存歌曲\n播放歌曲或等待空闲智能缓存后会自动显示在这里',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }
              final entry = entries[index - 1];
              return _TrackTile(
                key: ValueKey(entry.fileName),
                entry: entry,
                onPlay: () => _play(entries, index - 1),
                onDelete: () => _delete(entry),
              );
            },
          ),
        );
        return Scaffold(
          appBar: AppBar(
            leading: glassBackLeading(context),
            title: const Text('已缓存歌曲'),
            centerTitle: true,
          ),
          body: context.read<PlayerProvider?>() == null
              ? body
              : SecondaryMiniPlayerHost(child: body),
        );
      },
    );
  }

  Widget _summary(BuildContext context, List<CachedAudioEntry> entries) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final expressive = studioExpressiveSurfaceEnabled(context);
    final wide = expressive && MediaQuery.sizeOf(context).width >= 740;
    final used = formatAudioCacheBytes(_service.cachedBytes);
    final limit = formatAudioCacheBytes(_service.maxCacheBytes);
    final ratio = _service.cachedBytes / _service.maxCacheBytes;
    final actionsCard = expressive
        ? Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '共 ${entries.length} 首已缓存',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '已缓存音频直接保存在本机，点击可 0 流量离线秒播',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: entries.isEmpty ? null : () => _play(entries, 0),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('全部播放'),
                    ),
                    OutlinedButton.icon(
                      onPressed: entries.isEmpty ? null : _clear,
                      icon: const Icon(Icons.delete_sweep_outlined),
                      label: const Text('清空全部'),
                    ),
                  ],
                ),
              ],
            ),
          )
        : StudioSpotlightCard(
            color: cs.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(
                        '已用 $used / $limit',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text('共 ${entries.length} 首'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (MediaQuery.disableAnimationsOf(context))
                    LinearProgressIndicator(
                      value: ratio.clamp(0.0, 1.0).toDouble(),
                    )
                  else
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        end: ratio.clamp(0.0, 1.0).toDouble(),
                      ),
                      duration: const Duration(milliseconds: 240),
                      builder: (_, value, _) =>
                          LinearProgressIndicator(value: value),
                    ),
                  const SizedBox(height: 12),
                  const Text('已缓存音频直接保存在本机，点击可 0 流量离线秒播'),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed:
                            entries.isEmpty ? null : () => _play(entries, 0),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('全部播放'),
                      ),
                      OutlinedButton.icon(
                        onPressed: entries.isEmpty ? null : _clear,
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('清空全部'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: StudioLiveCacheStorage(service: _service),
                ),
                const SizedBox(width: 12),
                Expanded(flex: 10, child: actionsCard),
              ],
            ),
          )
        else ...[
          if (expressive) ...[
            StudioLiveCacheStorage(service: _service),
            const SizedBox(height: 10),
          ],
          actionsCard,
        ],
        if (entries.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final sort in _Sort.values)
                ChoiceChip(
                  label: Text(sort.label),
                  selected: _sort == sort,
                  onSelected: (_) => setState(() => _sort = sort),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    super.key,
    required this.entry,
    required this.onPlay,
    required this.onDelete,
  });

  final CachedAudioEntry entry;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      focusColor: Colors.transparent,
      onTap: onPlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            SmartArtworkImage(
              songId: entry.hash,
              artworkUri: entry.artworkUri,
              fallbackFilePath: entry.filePath,
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.displayTitle,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    entry.artist.isEmpty ? '未知歌手' : entry.artist,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  DefaultTextStyle(
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    child: Wrap(
                      spacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          entry.qualityLabel,
                          style: TextStyle(color: colors.primary),
                        ),
                        const Text('·'),
                        Text(formatAudioCacheBytes(entry.sizeBytes)),
                        const Text('·'),
                        Text('播放 ${entry.playCount} 次'),
                        if (entry.favorite)
                          Tooltip(
                            message: '收藏保护',
                            child: Icon(Icons.favorite, size: 15, color: colors.error),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '删除缓存',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}
