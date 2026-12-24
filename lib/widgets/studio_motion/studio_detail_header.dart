import 'package:material_ui/material_ui.dart';
import '../playlist_cover_hero.dart';
import '../smart_artwork_image.dart';

class StudioDetailHeader extends StatelessWidget {
  const StudioDetailHeader({
    super.key,
    required this.artwork,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.onPlay,
    required this.onShuffle,
    required this.onDownload,
    this.onFavorite,
    this.collected = false,
  });
  final String? artwork;
  final String tag, title, subtitle;
  final VoidCallback onPlay, onShuffle, onDownload;
  final VoidCallback? onFavorite;
  final bool collected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(16));
    Widget label(IconData icon, String title) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 20), const SizedBox(width: 4), Text(title)],
      ),
    );
    final style = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 46),
      shape: const StadiumBorder(),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 132,
                height: 132,
                decoration: const BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: PlaylistCoverHero(
                  tag: tag,
                  radius: radius,
                  child: SmartArtworkImage(
                    artworkUri: artwork,
                    size: 132,
                    borderRadius: 0,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: style,
                  onPressed: onPlay,
                  child: label(Icons.play_arrow_rounded, '播放全部'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                  style: style.copyWith(
                    backgroundColor: WidgetStatePropertyAll(
                      cs.surfaceContainerHigh,
                    ),
                    foregroundColor: WidgetStatePropertyAll(cs.onSurface),
                  ),
                  onPressed: onShuffle,
                  child: label(Icons.shuffle_rounded, '随机播放'),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                style: IconButton.styleFrom(
                  backgroundColor: cs.surfaceContainerHigh,
                  foregroundColor: cs.onSurface,
                ),
                tooltip: '批量下载歌曲',
                onPressed: onDownload,
                icon: const Icon(Icons.download_rounded),
              ),
              if (onFavorite != null)
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: cs.surfaceContainerHigh,
                    foregroundColor: collected ? cs.primary : cs.onSurface,
                  ),
                  tooltip: collected ? '取消收藏' : '收藏',
                  onPressed: onFavorite,
                  icon: Icon(
                    collected
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
