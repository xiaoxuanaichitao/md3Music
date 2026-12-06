import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/services/song_download_service.dart';
import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/widgets/crystal_ui_elements.dart';
import '../../data/models/song.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/kugou_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/smart_artwork_image.dart';
import '../player/full_player_route.dart';

/// 「绯晶雅韵 UI」专属主页殿堂（Sanctum）：
///
/// 深度重构主页视觉与交互层次，完整再现高雅极简晶石界面的核心构图：
/// - 顶部轻量 `♪ 发现/正在聆听《曲名》>` 徽章 + 极简工具图标；
/// - 中央缓旋星轨晶簇（播放中融汇当前封面微光） + `•─── EN 中文` 引导线菜单；
/// - 核心绯红切面菱形 `CONTINUE / 继续播放` 主按钮；
/// - `ARCHIVE //` 细线曲库元信息栏；
/// - 下方编号编辑风精选曲目列表与底部 `BGM //` 尾注。
class CrystalHomePage extends StatefulWidget {
  const CrystalHomePage({
    super.key,
    required this.onSwitchTab,
    required this.onOpenSearch,
    required this.onOpenSettings,
  });

  final ValueChanged<int> onSwitchTab;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;

  @override
  State<CrystalHomePage> createState() => _CrystalHomePageState();
}

class _CrystalHomePageState extends State<CrystalHomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbitController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    )..repeat();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    super.dispose();
  }

  List<Song> _resolveFeaturedSongs(
    KugouProvider kugou,
    FavoritesProvider favs,
    LibraryProvider library,
  ) {
    final rec = kugou.recommendSongsAsSongs;
    if (rec.isNotEmpty) return rec;
    final discover = kugou.homeDiscoverSongsAsSongs;
    if (discover.isNotEmpty) return discover;
    if (favs.favorites.isNotEmpty) return favs.favorites;
    return library.songs;
  }

  String _featuredSectionLabel(
    KugouProvider kugou,
    FavoritesProvider favs,
  ) {
    if (kugou.recommendSongsAsSongs.isNotEmpty) return 'DAILY // 每日推荐';
    if (kugou.homeDiscoverSongsAsSongs.isNotEmpty) return 'DISCOVER // 精选推荐';
    if (favs.favorites.isNotEmpty) return 'ARCHIVE // 我的收藏';
    return 'LIBRARY // 本地曲库';
  }

  void _handleContinueTap(
    BuildContext context,
    PlayerProvider player,
    List<Song> featured,
  ) {
    AppHaptics.lightImpact(HapticCategory.control);
    if (player.currentSong != null) {
      if (!player.isPlaying) {
        player.resume();
      }
      openFullPlayer(context);
      return;
    }
    if (featured.isNotEmpty) {
      final first = featured.first;
      if (first.isOnline) {
        player.playOnlinePlaylist(featured, 0);
      } else {
        player.playPlaylist(featured, 0);
      }
      openFullPlayer(context);
      return;
    }
    widget.onSwitchTab(1);
  }

  void _playFeaturedAt(
    PlayerProvider player,
    List<Song> list,
    int index,
  ) {
    AppHaptics.lightImpact(HapticCategory.control);
    final song = list[index];
    if (song.isOnline) {
      player.playOnlinePlaylist(list, index);
    } else {
      player.playPlaylist(list, index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && _orbitController.isAnimating) {
      _orbitController.stop();
    } else if (!reduceMotion && !_orbitController.isAnimating) {
      _orbitController.repeat();
    }

    final player = context.watch<PlayerProvider>();
    final kugou = context.watch<KugouProvider>();
    final favs = context.watch<FavoritesProvider>();
    final library = context.watch<LibraryProvider>();
    final themeProvider = context.watch<ThemeProvider>();

    final Song? currentSong = player.currentSong;
    final List<Song> featured = _resolveFeaturedSongs(kugou, favs, library);
    final String sectionTitle = _featuredSectionLabel(kugou, favs);
    final double topInset = MediaQuery.paddingOf(context).top;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool wideHero = constraints.maxWidth >= 600;
        return CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // 1. 顶部极简发现徽章 + 操作栏
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wideHero ? 28 : 16,
                  topInset + 12,
                  wideHero ? 28 : 16,
                  8,
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _handleContinueTap(
                          context,
                          player,
                          featured,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: ShapeDecoration(
                            color: cs.onSurface.withValues(
                              alpha: isLight ? 0.06 : 0.10,
                            ),
                            shape: BeveledRectangleBorder(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(6),
                              ),
                              side: BorderSide(
                                color: gold.withValues(alpha: 0.32),
                                width: 0.75,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.music_note_rounded,
                                size: 13,
                                color: cs.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  currentSong != null
                                      ? '正在聆听《${currentSong.displayName}》'
                                      : (featured.isNotEmpty
                                            ? '发现《${featured.first.displayName}》'
                                            : '天乐 · 绯晶雅韵'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: cs.onSurface.withValues(alpha: 0.86),
                                    fontSize: 11.5,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: cs.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CrystalGhostIconButton(
                      icon: Icons.search_rounded,
                      color: cs.onSurface.withValues(alpha: 0.78),
                      onTap: widget.onOpenSearch,
                    ),
                    _CrystalGhostIconButton(
                      icon: isLight
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      color: gold,
                      onTap: () {
                        AppHaptics.lightImpact(HapticCategory.control);
                        themeProvider.setThemeMode(
                          isLight ? ThemeMode.dark : ThemeMode.light,
                        );
                      },
                    ),
                    _CrystalGhostIconButton(
                      icon: Icons.tune_rounded,
                      color: cs.onSurface.withValues(alpha: 0.78),
                      onTap: widget.onOpenSettings,
                    ),
                  ],
                ),
              ),
            ),

            // 2. 核心主视觉殿堂（完整复刻参考图构图：星轨晶簇 + 引导线菜单 + 绯红菱形 CONTINUE + ARCHIVE 底栏）
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wideHero ? 36 : 20,
                  wideHero ? 26 : 16,
                  wideHero ? 36 : 20,
                  20,
                ),
                child: wideHero
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Center(
                              child: _CrystalHeroOrbitalCenterpiece(
                                orbit: _orbitController,
                                isLight: isLight,
                                currentSong: currentSong,
                                primary: cs.primary,
                                gold: gold,
                                ink: cs.onSurface,
                                size: 210,
                                onTap: () => _handleContinueTap(
                                  context,
                                  player,
                                  featured,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 6,
                            child: _CrystalHeroMenuColumn(
                              currentSong: currentSong,
                              isPlaying: player.isPlaying,
                              libraryCount: library.allSongs.length,
                              favCount: favs.favorites.length,
                              isLoggedIn: kugou.isLoggedIn,
                              onSwitchTab: widget.onSwitchTab,
                              onOpenSearch: widget.onOpenSearch,
                              onOpenSettings: widget.onOpenSettings,
                              onContinue: () => _handleContinueTap(
                                context,
                                player,
                                featured,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: _CrystalHeroOrbitalCenterpiece(
                              orbit: _orbitController,
                              isLight: isLight,
                              currentSong: currentSong,
                              primary: cs.primary,
                              gold: gold,
                              ink: cs.onSurface,
                              size: 174,
                              onTap: () => _handleContinueTap(
                                context,
                                player,
                                featured,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _CrystalHeroMenuColumn(
                            currentSong: currentSong,
                            isPlaying: player.isPlaying,
                            libraryCount: library.allSongs.length,
                            favCount: favs.favorites.length,
                            isLoggedIn: kugou.isLoggedIn,
                            onSwitchTab: widget.onSwitchTab,
                            onOpenSearch: widget.onOpenSearch,
                            onOpenSettings: widget.onOpenSettings,
                            onContinue: () => _handleContinueTap(
                              context,
                              player,
                              featured,
                            ),
                          ),
                        ],
                      ),
              ),
            ),

            // 3. 精选曲目分栏标题
            if (featured.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wideHero ? 36 : 20,
                    8,
                    wideHero ? 36 : 20,
                    10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        transform: Matrix4.rotationZ(math.pi / 4),
                        transformAlignment: Alignment.center,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        sectionTitle,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          height: 0.7,
                          color: gold.withValues(alpha: 0.32),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _playFeaturedAt(player, featured, 0),
                        child: Text(
                          'PLAY ALL',
                          style: TextStyle(
                            color: cs.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 4. 精选编辑风编号曲目列表
            if (featured.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: wideHero ? 36 : 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final song = featured[index];
                      final isCurrent = currentSong?.id == song.id;
                      final isFav = favs.isFavorite(song.id);
                      return _CrystalTrackRow(
                        index: index + 1,
                        song: song,
                        isCurrent: isCurrent,
                        isPlaying: isCurrent && player.isPlaying,
                        isFavorite: isFav,
                        gold: gold,
                        onTap: () => _playFeaturedAt(player, featured, index),
                        onToggleFavorite: () {
                          AppHaptics.lightImpact(HapticCategory.control);
                          favs.toggleFavorite(song);
                        },
                        onDownload: () =>
                            SongDownloadService.showDownloadQualityDialog(
                              context,
                              song,
                            ),
                      );
                    },
                    childCount: math.min(featured.length, 12),
                  ),
                ),
              ),

            // 5. 底部精致注脚（呼应参考图左下操作提示 & 右下 BGM //）
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wideHero ? 36 : 20,
                  24,
                  wideHero ? 36 : 20,
                  20,
                ),
                child: Column(
                  children: [
                    Container(
                      height: 0.6,
                      color: cs.outlineVariant.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'TIANLE // CRYSTAL SANCTUM',
                          style: TextStyle(
                            color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                            fontSize: 9.5,
                            letterSpacing: 1.4,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            '♪ BGM // ${currentSong?.displayName ?? '静谧待机'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                              fontSize: 9.5,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 中央星轨晶簇核心：外圈缓旋星轨 + 虹彩晶簇，播歌时在中央嵌合微光封面徽章。
class _CrystalHeroOrbitalCenterpiece extends StatelessWidget {
  const _CrystalHeroOrbitalCenterpiece({
    required this.orbit,
    required this.isLight,
    required this.currentSong,
    required this.primary,
    required this.gold,
    required this.ink,
    required this.size,
    required this.onTap,
  });

  final Animation<double> orbit;
  final bool isLight;
  final Song? currentSong;
  final Color primary;
  final Color gold;
  final Color ink;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 缓旋星轨细环
            AnimatedBuilder(
              animation: orbit,
              builder: (context, _) => Transform.rotate(
                angle: orbit.value * math.pi * 2,
                child: CustomPaint(
                  size: Size.square(size),
                  painter: _HeroOrbitRingsPainter(
                    isLight: isLight,
                    primary: primary,
                    gold: gold,
                    ink: ink,
                  ),
                ),
              ),
            ),
            // 中央虹彩晶簇（或播歌时的切角晶石封面徽章）
            CrystalClusterEmblem(isLight: isLight, size: size * 0.82),
            if (currentSong != null)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: ShapeDecoration(
                  color: isLight
                      ? CrystalPalette.lightCanvas
                      : CrystalPalette.darkCanvas,
                  shape: BeveledRectangleBorder(
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                    side: BorderSide(color: gold, width: 1.1),
                  ),
                ),
                child: ClipPath(
                  clipper: const ShapeBorderClipper(
                    shape: BeveledRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  ),
                  child: SmartArtworkImage(
                    artworkUri: currentSong!.artworkUri,
                    fallbackFilePath: currentSong!.localPath,
                    songId: currentSong!.id,
                    size: size * 0.34,
                    borderRadius: 0,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroOrbitRingsPainter extends CustomPainter {
  const _HeroOrbitRingsPainter({
    required this.isLight,
    required this.primary,
    required this.gold,
    required this.ink,
  });

  final bool isLight;
  final Color primary;
  final Color gold;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2, size.height / 2);
    final double rOuter = size.width * 0.46;
    final double rInner = size.width * 0.39;

    final Paint outerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = ink.withValues(alpha: isLight ? 0.24 : 0.28);

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: rOuter),
      -math.pi * 0.65,
      math.pi * 1.18,
      false,
      outerPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: rInner),
      math.pi * 0.22,
      math.pi * 0.92,
      false,
      outerPaint..color = gold.withValues(alpha: 0.48),
    );

    // 轨道小卫星点（绯红 + 香槟金）
    final Offset sat1 = Offset(
      c.dx + rOuter * math.cos(-math.pi * 0.65),
      c.dy + rOuter * math.sin(-math.pi * 0.65),
    );
    final Offset sat2 = Offset(
      c.dx + rInner * math.cos(math.pi * 1.14),
      c.dy + rInner * math.sin(math.pi * 1.14),
    );
    canvas.drawCircle(sat1, 2.8, Paint()..color = primary);
    canvas.drawCircle(sat2, 2.2, Paint()..color = gold);
  }

  @override
  bool shouldRepaint(covariant _HeroOrbitRingsPainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.primary != primary ||
      oldDelegate.gold != gold ||
      oldDelegate.ink != ink;
}

/// 右侧（竖屏为下方）`•───` 引导线菜单 + 绯红切面菱形 `CONTINUE` + `ARCHIVE //` 状态条。
class _CrystalHeroMenuColumn extends StatelessWidget {
  const _CrystalHeroMenuColumn({
    required this.currentSong,
    required this.isPlaying,
    required this.libraryCount,
    required this.favCount,
    required this.isLoggedIn,
    required this.onSwitchTab,
    required this.onOpenSearch,
    required this.onOpenSettings,
    required this.onContinue,
  });

  final Song? currentSong;
  final bool isPlaying;
  final int libraryCount;
  final int favCount;
  final bool isLoggedIn;
  final ValueChanged<int> onSwitchTab;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    Widget leaderItem(
      String en,
      String zh,
      VoidCallback onTap, {
      bool accent = false,
    }) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6.5),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: accent ? cs.primary : cs.onSurfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
              Container(
                width: 24,
                height: 0.85,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: (accent ? cs.primary : cs.onSurfaceVariant).withValues(
                  alpha: 0.55,
                ),
              ),
              Text(
                en,
                style: TextStyle(
                  color: accent ? cs.primary : cs.onSurface,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                zh,
                style: TextStyle(
                  color: accent
                      ? cs.primary.withValues(alpha: 0.85)
                      : cs.onSurfaceVariant,
                  fontSize: 11.5,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final String ctaTitle = currentSong != null ? 'CONTINUE' : 'PLAY MUSIC';
    final String ctaSub = currentSong != null
        ? '${isPlaying ? '正在播放' : '继续播放'} · ${currentSong!.displayName}'
        : '开启今日绯晶乐章';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leaderItem('DISCOVER', '发现音乐', () => onSwitchTab(1), accent: true),
              leaderItem('ARCHIVE', '收藏歌单', () => onSwitchTab(2)),
              leaderItem('LIBRARY', '本地曲库', () => onSwitchTab(3)),
              leaderItem('SEARCH', '检索曲目', onOpenSearch),
              leaderItem('SETTINGS', '系统设置', onOpenSettings),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CrystalFacetedButton(
          title: ctaTitle,
          subtitle: ctaSub,
          height: 52,
          onTap: onContinue,
        ),
        const SizedBox(height: 12),
        Container(
          height: 0.75,
          color: gold.withValues(alpha: 0.35),
        ),
        const SizedBox(height: 7),
        Text(
          'ARCHIVE // 曲库 $libraryCount 首 · 收藏 $favCount 首 · ${isLoggedIn ? '已连接在线音源' : '本地离线模式'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 10,
            letterSpacing: 0.9,
          ),
        ),
      ],
    );
  }
}

/// 编号编辑风曲目行（无灰框水波，当前曲目呈现绯红菱形标记）。
class _CrystalTrackRow extends StatelessWidget {
  const _CrystalTrackRow({
    required this.index,
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.isFavorite,
    required this.gold,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onDownload,
  });

  final int index;
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final bool isFavorite;
  final Color gold;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final numLabel = index.toString().padLeft(2, '0');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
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
              width: 28,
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
                      alpha: isCurrent ? 0.8 : 0.42,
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
                      letterSpacing: 0.3,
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
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
            _CrystalGhostIconButton(
              icon: isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: isFavorite ? cs.primary : cs.onSurfaceVariant,
              size: 18,
              onTap: onToggleFavorite,
            ),
            if (SongDownloadService.isDownloadable(song))
              _CrystalGhostIconButton(
                icon: Icons.download_outlined,
                color: cs.onSurfaceVariant,
                size: 18,
                onTap: onDownload,
              ),
          ],
        ),
      ),
    );
  }
}

/// 零灰框极简图标按钮。
class _CrystalGhostIconButton extends StatelessWidget {
  const _CrystalGhostIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 20,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: size, color: color),
      ),
    );
  }
}
