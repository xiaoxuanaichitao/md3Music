import 'package:material_ui/material_ui.dart';
import '../../core/utils/artwork_color_extractor.dart';
import '../playlist_cover_hero.dart';
import '../smart_artwork_image.dart';
import 'studio_expressive_chrome.dart';
import 'studio_detail_header.dart';

class StudioCoverPoster extends StatefulWidget {
  const StudioCoverPoster({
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
    this.onMore,
    this.kind,
    this.description,
  });
  final String? artwork;
  final String tag, title, subtitle;
  final VoidCallback onPlay, onShuffle, onDownload;
  final VoidCallback? onFavorite;
  final bool collected;
  final VoidCallback? onMore;
  final String? kind, description;

  StudioDetailHeader compactHeader() => StudioDetailHeader(
    artwork: artwork,
    tag: tag,
    title: title,
    subtitle: subtitle,
    onPlay: onPlay,
    onShuffle: onShuffle,
    onDownload: onDownload,
    onFavorite: onFavorite,
    collected: collected,
  );

  @override
  State<StudioCoverPoster> createState() => _StudioCoverPosterState();
}

class _StudioCoverPosterState extends State<StudioCoverPoster> {
  late Future<Color?> color = ArtworkColorExtractor.extract(widget.artwork);
  @override
  void didUpdateWidget(StudioCoverPoster old) {
    super.didUpdateWidget(old);
    if (old.artwork != widget.artwork) {
      color = ArtworkColorExtractor.extract(widget.artwork);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Color?>(
      future: color,
      builder: (context, snapshot) {
        final seed = HSLColor.fromColor(
          snapshot.data ?? Theme.of(context).colorScheme.primary,
        );
        final tone = seed.withSaturation(seed.saturation.clamp(.48, .82));
        double topL = .38;
        while (topL > .16 &&
            tone.withLightness(topL).toColor().computeLuminance() > .18) {
          topL -= .02;
        }
        final top = tone.withLightness(topL).toColor();
        final dark = tone.withLightness((topL - .12).clamp(.08, .22)).toColor();
        Widget button(String label, IconData icon, VoidCallback action) =>
            IconButton.filled(
              tooltip: label,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: .15),
                foregroundColor: Colors.white,
              ),
              onPressed: action,
              icon: Icon(icon, size: 21),
            );
        if (widget.kind != null) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, dark],
              ),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                height: 1.35,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black38,
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: PlaylistCoverHero(
                        tag: widget.tag,
                        radius: BorderRadius.circular(20),
                        child: SmartArtworkImage(
                          size: 260,
                          borderRadius: 20,
                          artworkUri: widget.artwork,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    widget.kind!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Colors.white70,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.description?.trim().isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        widget.description!,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: dark,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: widget.onPlay,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('播放'),
                        ),
                        const SizedBox(width: 4),
                        button('随机播放', Icons.shuffle_rounded, widget.onShuffle),
                        button(
                          '批量下载歌曲',
                          Icons.download_rounded,
                          widget.onDownload,
                        ),
                        if (widget.onFavorite != null)
                          button(
                            widget.collected ? '取消收藏' : '收藏',
                            widget.collected
                                ? Icons.favorite
                                : Icons.favorite_border,
                            widget.onFavorite!,
                          ),
                        if (widget.onMore != null)
                          button(
                            '更多',
                            Icons.more_horiz_rounded,
                            widget.onMore!,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [top, dark],
            ),
            boxShadow: [
              BoxShadow(
                color: dark.withValues(alpha: .2),
                offset: const Offset(0, 7),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black38,
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: PlaylistCoverHero(
                      tag: widget.tag,
                      radius: BorderRadius.circular(18),
                      child: SmartArtworkImage(
                        size: 104,
                        borderRadius: 18,
                        artworkUri: widget.artwork,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            height: 1.18,
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          widget.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: StudioExpressiveSplitActions(
                      primaryBackground: Colors.white,
                      primaryForeground: dark,
                      secondaryBackground: Colors.white.withValues(alpha: .14),
                      secondaryForeground: Colors.white,
                      onPlayAll: widget.onPlay,
                      onShuffle: widget.onShuffle,
                      trailing: button(
                        '批量下载歌曲',
                        Icons.download_rounded,
                        widget.onDownload,
                      ),
                    ),
                  ),
                  if (widget.onFavorite != null) ...[
                    const SizedBox(width: 4),
                    button(
                      widget.collected ? '取消收藏' : '收藏',
                      widget.collected ? Icons.favorite : Icons.favorite_border,
                      widget.onFavorite!,
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
