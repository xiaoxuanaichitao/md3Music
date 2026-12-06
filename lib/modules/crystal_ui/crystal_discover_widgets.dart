import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/services/song_download_service.dart';
import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/models/song.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/kugou_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/smart_artwork_image.dart';
import '../player/full_player_route.dart';

/// 绯晶雅韵「发现页」顶栏状态徽章：
///
/// 填补 `发现` 标题与右侧图标之间的视觉空白区：
/// - 播放中 / 已有曲目：展示 `♪ 正在聆听《曲名》>`，点击直达完整播放页；
/// - 待机时：展示 `♪ 发现《今日推荐》>`，点击直接起播每日推荐首曲。
class CrystalDiscoverStatusPill extends StatelessWidget {
  const CrystalDiscoverStatusPill({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    final player = context.watch<PlayerProvider?>();
    final kugou = context.watch<KugouProvider?>();
    final Song? currentSong = player?.currentSong;
    final List<Song> recSongs = kugou?.recommendSongsAsSongs ?? const [];

    final String label = currentSong != null
        ? '正在聆听《${currentSong.displayName}》'
        : (recSongs.isNotEmpty
              ? '发现《${recSongs.first.displayName}》'
              : 'TIANLE // 绯晶雅韵');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AppHaptics.lightImpact(HapticCategory.navigation);
        if (currentSong != null) {
          openFullPlayer(context);
          return;
        }
        if (recSongs.isNotEmpty && player != null) {
          player.playOnlinePlaylist(recSongs, 0);
          openFullPlayer(context);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: ShapeDecoration(
          color: cs.onSurface.withValues(alpha: isLight ? 0.05 : 0.09),
          shape: BeveledRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            side: BorderSide(color: gold.withValues(alpha: 0.36), width: 0.75),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_note_rounded, size: 12.5, color: cs.primary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.85),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.chevron_right_rounded,
              size: 14,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// 绯晶雅韵「发现页」编辑风区块标题栏：`♦ EN // 中文标题 ──────── ›`。
class CrystalDiscoverSectionHeader extends StatelessWidget {
  const CrystalDiscoverSectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  static String _enTagFor(String title) {
    return switch (title) {
      '每日推荐' => 'DAILY',
      '刷歌推荐' => 'DISCOVER',
      '新歌速递' => 'NEW',
      '新碟上架' => 'ALBUMS',
      _ => 'SECTION',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          transform: Matrix4.rotationZ(math.pi / 4),
          transformAlignment: Alignment.center,
          color: cs.primary,
        ),
        const SizedBox(width: 9),
        Text(
          '${_enTagFor(title)} // ',
          style: TextStyle(
            color: cs.primary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.6,
          ),
        ),
        Text(
          title,
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 0.7,
            color: gold.withValues(alpha: 0.34),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 4),
          trailing!,
        ],
      ],
    );
  }
}

/// 绯晶雅韵「发现页」编号编辑风曲目行（切角双细线封面 + 绯红菱形播放标 + 零灰框收藏/下载）。
class CrystalDiscoverTrackRow extends StatelessWidget {
  const CrystalDiscoverTrackRow({
    super.key,
    required this.index,
    required this.song,
    required this.onTap,
  });

  final int index;
  final Song song;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    final player = context.watch<PlayerProvider?>();
    final favs = context.watch<FavoritesProvider?>();
    final bool isCurrent = player?.currentSong?.id == song.id;
    final bool isFav = favs?.isFavorite(song.id) ?? false;
    final String numLabel = index.toString().padLeft(2, '0');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AppHaptics.lightImpact(HapticCategory.listItem);
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? cs.primaryContainer.withValues(alpha: 0.28)
              : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.42),
              width: 0.6,
            ),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Center(
                child: isCurrent
                    ? Container(
                        width: 7,
                        height: 7,
                        transform: Matrix4.rotationZ(math.pi / 4),
                        transformAlignment: Alignment.center,
                        color: cs.primary,
                      )
                    : Text(
                        numLabel,
                        style: TextStyle(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.8,
                        ),
                      ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(1.2),
              decoration: ShapeDecoration(
                shape: BeveledRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(5)),
                  side: BorderSide(
                    color: (isCurrent ? cs.primary : gold).withValues(
                      alpha: isCurrent ? 0.85 : 0.42,
                    ),
                    width: 0.8,
                  ),
                ),
              ),
              child: ClipPath(
                clipper: const ShapeBorderClipper(
                  shape: BeveledRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
                ),
                child: SmartArtworkImage(
                  artworkUri: song.artworkUri,
                  fallbackFilePath: song.localPath,
                  songId: song.id,
                  size: 40,
                  borderRadius: 0,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isCurrent ? cs.primary : cs.onSurface,
                      fontSize: 13.5,
                      fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                      letterSpacing: 0.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artist.isEmpty ? '未知歌手' : song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 11,
                      letterSpacing: 0.25,
                    ),
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                AppHaptics.lightImpact(HapticCategory.control);
                favs?.toggleFavorite(song);
              },
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                  color: isFav ? cs.primary : cs.onSurfaceVariant,
                ),
              ),
            ),
            if (SongDownloadService.isDownloadable(song))
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => SongDownloadService.showDownloadQualityDialog(
                  context,
                  song,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Icon(
                    Icons.download_outlined,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
