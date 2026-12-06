import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/services/song_cover_saver.dart';
import '../../core/services/song_download_service.dart';
import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/widgets/crystal_ui_elements.dart';
import '../../data/models/song.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import '../../widgets/smart_artwork_image.dart';
import '../player/lyrics_view.dart';

/// 「绯晶雅韵 UI」完全重构的专属全屏播放殿堂：
///
/// 彻底替换默认播放页视觉，呈现：
/// - 凝霜白 / 曜石黑星轨晶屑全景画布；
/// - 中央缓旋星轨双环 + 切角晶石封面框（点击切换实时同步歌词）；
/// - `•─── 歌手 · 专辑 ───•` 细线编排信息栏；
/// - 极细绯红鎏金进度轨 + 菱形指示游标；
/// - 绯红切面菱形主播放/暂停键与切角队列弹层。
class CrystalFullPlayer extends StatefulWidget {
  const CrystalFullPlayer({super.key});

  @override
  State<CrystalFullPlayer> createState() => _CrystalFullPlayerState();
}

class _CrystalFullPlayerState extends State<CrystalFullPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbitController;
  bool _showLyrics = false;
  String? _loadedLyricSongId;
  String _lyricsText = '';
  bool _loadingLyrics = false;
  double? _draggingProgress;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    );
  }

  @override
  void dispose() {
    _orbitController.dispose();
    super.dispose();
  }

  void _syncOrbitAnimation(bool playing, bool reduceMotion) {
    if (reduceMotion || !playing) {
      if (_orbitController.isAnimating) {
        _orbitController.stop();
      }
    } else {
      if (!_orbitController.isAnimating) {
        _orbitController.repeat();
      }
    }
  }

  Future<void> _ensureLyricsLoaded(Song song) async {
    if (_loadedLyricSongId == song.id) return;
    _loadedLyricSongId = song.id;

    final local = song.localLyrics?.trim();
    if (local != null && local.isNotEmpty) {
      if (mounted) {
        setState(() {
          _lyricsText = local;
          _loadingLyrics = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _lyricsText = '';
        _loadingLyrics = true;
      });
    }

    try {
      final result = await KugouApiClient().getLyric(
        song.id,
        songName: song.artist.isNotEmpty
            ? '${song.artist} - ${song.title}'
            : song.title,
        fmt: 'lrc',
        decode: true,
      );
      if (!mounted || _loadedLyricSongId != song.id) return;
      setState(() {
        _lyricsText = (result?.decodedContent ?? result?.content ?? '').trim();
        _loadingLyrics = false;
      });
    } catch (_) {
      if (!mounted || _loadedLyricSongId != song.id) return;
      setState(() => _loadingLyrics = false);
    }
  }

  String _formatDuration(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 359999);
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _openQueueSheet(BuildContext context, PlayerProvider player) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cs.surfaceContainerLowest,
      shape: BeveledRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        side: BorderSide(color: gold.withValues(alpha: 0.45), width: 0.9),
      ),
      builder: (sheetCtx) {
        final queue = player.playlist;
        final currentId = player.currentSong?.id;
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetCtx).height * 0.56,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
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
                        'PLAYLIST // 队列 (${queue.length})',
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.8,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(sheetCtx).pop(),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 0.7, color: gold.withValues(alpha: 0.35)),
                Expanded(
                  child: queue.isEmpty
                      ? Center(
                          child: Text(
                            'ARCHIVE // 队列为空',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                              letterSpacing: 1.2,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: queue.length,
                          itemBuilder: (ctx, idx) {
                            final item = queue[idx];
                            final active = item.id == currentId;
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                AppHaptics.lightImpact(HapticCategory.control);
                                player.playSongAt(idx);
                                Navigator.of(sheetCtx).pop();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? cs.primaryContainer.withValues(
                                          alpha: 0.32,
                                        )
                                      : Colors.transparent,
                                  border: Border(
                                    bottom: BorderSide(
                                      color: cs.outlineVariant.withValues(
                                        alpha: 0.38,
                                      ),
                                      width: 0.6,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: active
                                          ? Center(
                                              child: Container(
                                                width: 7,
                                                height: 7,
                                                transform: Matrix4.rotationZ(
                                                  math.pi / 4,
                                                ),
                                                transformAlignment:
                                                    Alignment.center,
                                                color: cs.primary,
                                              ),
                                            )
                                          : Text(
                                              (idx + 1)
                                                  .toString()
                                                  .padLeft(2, '0'),
                                              style: TextStyle(
                                                color: cs.onSurfaceVariant,
                                                fontSize: 11,
                                              ),
                                            ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: active
                                                  ? cs.primary
                                                  : cs.onSurface,
                                              fontSize: 13.5,
                                              fontWeight: active
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                          Text(
                                            item.artist.isEmpty
                                                ? '未知歌手'
                                                : item.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: cs.onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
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

    final player = context.watch<PlayerProvider>();
    final favs = context.watch<FavoritesProvider>();
    final Song? song = player.currentSong;

    _syncOrbitAnimation(player.isPlaying, reduceMotion);
    if (_showLyrics && song != null && _loadedLyricSongId != song.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureLyricsLoaded(song);
      });
    }

    final bool isFav = song != null && favs.isFavorite(song.id);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const CrystalAmbientBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  // 顶部栏：下拉关闭 + NOW PLAYING // 绯晶音律 + 歌词/下载/封面
                  Row(
                    children: [
                      _CrystalPlayerIconBtn(
                        icon: Icons.keyboard_arrow_down_rounded,
                        size: 26,
                        color: cs.onSurface,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'NOW PLAYING',
                              style: TextStyle(
                                color: cs.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 3.0,
                              ),
                            ),
                            Text(
                              '绯晶音律 // SANCTUM',
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 9.5,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CrystalPlayerIconBtn(
                        icon: _showLyrics
                            ? Icons.album_outlined
                            : Icons.lyrics_outlined,
                        size: 21,
                        color: _showLyrics ? cs.primary : cs.onSurfaceVariant,
                        onTap: () {
                          AppHaptics.lightImpact(HapticCategory.control);
                          setState(() => _showLyrics = !_showLyrics);
                          if (_showLyrics && song != null) {
                            _ensureLyricsLoaded(song);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // 中央舞台：星轨晶石封面 ↔ 同步歌词
                  Expanded(
                    child: song == null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CrystalClusterEmblem(
                                  isLight: isLight,
                                  size: 148,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'STANDBY // 静谧待机',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 12,
                                    letterSpacing: 2.2,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            child: _showLyrics
                                ? _buildLyricsStage(song, player, cs)
                                : _buildCoverStage(
                                    song,
                                    isLight,
                                    cs,
                                    gold,
                                  ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  // 曲目标题 + `•─── 歌手 · 专辑 ───•`
                  if (song != null) ...[
                    Text(
                      song.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 3.5,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 18,
                          height: 0.75,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          color: gold.withValues(alpha: 0.55),
                        ),
                        Flexible(
                          child: Text(
                            song.album.isNotEmpty
                                ? '${song.artist} · ${song.album}'
                                : (song.artist.isEmpty ? '未知歌手' : song.artist),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        Container(
                          width: 18,
                          height: 0.75,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          color: gold.withValues(alpha: 0.55),
                        ),
                        Container(
                          width: 3.5,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // 极细绯红鎏金进度轨 + 菱形游标
                    _buildProgressBar(song, player, cs, gold),
                    const SizedBox(height: 18),
                    // 切面绯红菱形核心播控栏
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _CrystalPlayerIconBtn(
                          icon: player.shuffleEnabled
                              ? Icons.shuffle_rounded
                              : (player.loopMode == AppLoopMode.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded),
                          size: 21,
                          color: (player.shuffleEnabled ||
                                  player.loopMode != AppLoopMode.off)
                              ? cs.primary
                              : cs.onSurfaceVariant,
                          onTap: () {
                            AppHaptics.lightImpact(HapticCategory.control);
                            if (player.shuffleEnabled) {
                              player.toggleShuffle();
                            } else if (player.loopMode == AppLoopMode.all) {
                              player.toggleLoopMode();
                            } else if (player.loopMode == AppLoopMode.one) {
                              player.toggleLoopMode();
                              player.toggleShuffle();
                            } else {
                              player.toggleLoopMode();
                            }
                          },
                        ),
                        _CrystalPlayerIconBtn(
                          icon: Icons.skip_previous_rounded,
                          size: 30,
                          color: cs.onSurface,
                          onTap: () {
                            AppHaptics.lightImpact(HapticCategory.control);
                            player.previous();
                          },
                        ),
                        // 中央主播放/暂停绯红切面菱形按钮
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            AppHaptics.lightImpact(HapticCategory.control);
                            if (player.isPlaying) {
                              player.pause();
                            } else {
                              player.resume();
                            }
                          },
                          child: SizedBox(
                            width: 88,
                            height: 52,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: CrystalNavDiamondPainter(
                                      isLight: isLight,
                                      primary: cs.primary,
                                      gold: gold,
                                    ),
                                  ),
                                ),
                                Icon(
                                  player.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ],
                            ),
                          ),
                        ),
                        _CrystalPlayerIconBtn(
                          icon: Icons.skip_next_rounded,
                          size: 30,
                          color: cs.onSurface,
                          onTap: () {
                            AppHaptics.lightImpact(HapticCategory.control);
                            player.next();
                          },
                        ),
                        _CrystalPlayerIconBtn(
                          icon: isFav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 22,
                          color: isFav ? cs.primary : cs.onSurfaceVariant,
                          onTap: () {
                            AppHaptics.lightImpact(HapticCategory.control);
                            favs.toggleFavorite(song);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // 底部细线工具栏（下载 / 封面 / 队列）
                    Container(
                      height: 0.7,
                      color: gold.withValues(alpha: 0.30),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        if (SongDownloadService.isDownloadable(song))
                          _CrystalFooterAction(
                            icon: Icons.download_outlined,
                            label: 'DOWNLOAD',
                            color: cs.onSurfaceVariant,
                            onTap: () =>
                                SongDownloadService.showDownloadQualityDialog(
                                  context,
                                  song,
                                ),
                          ),
                        _CrystalFooterAction(
                          icon: Icons.image_outlined,
                          label: 'COVER',
                          color: cs.onSurfaceVariant,
                          onTap: () => SongCoverSaver.showCoverPreviewDialog(
                            context,
                            song,
                          ),
                        ),
                        _CrystalFooterAction(
                          icon: Icons.queue_music_rounded,
                          label: 'QUEUE (${player.playlist.length})',
                          color: cs.onSurfaceVariant,
                          onTap: () => _openQueueSheet(context, player),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverStage(
    Song song,
    bool isLight,
    ColorScheme cs,
    Color gold,
  ) {
    return LayoutBuilder(
      key: const ValueKey('crystal_cover_stage'),
      builder: (context, constraints) {
        final double stageSize = math
            .min(constraints.maxWidth, constraints.maxHeight)
            .clamp(210.0, 310.0);
        final double coverSize = stageSize * 0.66;
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              AppHaptics.lightImpact(HapticCategory.control);
              setState(() => _showLyrics = true);
              _ensureLyricsLoaded(song);
            },
            child: SizedBox(
              width: stageSize,
              height: stageSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _orbitController,
                    builder: (context, _) => Transform.rotate(
                      angle: _orbitController.value * math.pi * 2,
                      child: CustomPaint(
                        size: Size.square(stageSize),
                        painter: _FullPlayerOrbitPainter(
                          isLight: isLight,
                          primary: cs.primary,
                          gold: gold,
                          ink: cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                  // 切角双层香槟金晶石相框
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: ShapeDecoration(
                      color: cs.surfaceContainerLowest.withValues(alpha: 0.9),
                      shape: BeveledRectangleBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(24),
                        ),
                        side: BorderSide(
                          color: gold.withValues(alpha: 0.72),
                          width: 1.15,
                        ),
                      ),
                    ),
                    child: ClipPath(
                      clipper: const ShapeBorderClipper(
                        shape: BeveledRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(20)),
                        ),
                      ),
                      child: SmartArtworkImage(
                        artworkUri: song.artworkUri,
                        fallbackFilePath: song.localPath,
                        songId: song.id,
                        size: coverSize,
                        borderRadius: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLyricsStage(
    Song song,
    PlayerProvider player,
    ColorScheme cs,
  ) {
    if (_loadingLyrics) {
      return Center(
        key: const ValueKey('crystal_lyrics_loading'),
        child: Text(
          'LOADING LYRICS // 正在载入词韵…',
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12,
            letterSpacing: 1.5,
          ),
        ),
      );
    }
    if (_lyricsText.isEmpty) {
      return GestureDetector(
        key: const ValueKey('crystal_lyrics_empty'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showLyrics = false),
        child: Center(
          child: Text(
            'INSTRUMENTAL // 暂无歌词，轻触返回封面',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 12,
              letterSpacing: 1.2,
            ),
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('crystal_lyrics_view'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LyricsView(
        lyrics: _lyricsText,
        position: player.position,
        positionListenable: player.positionNotifier,
        onSeek: (target) => player.seek(target),
      ),
    );
  }

  Widget _buildProgressBar(
    Song song,
    PlayerProvider player,
    ColorScheme cs,
    Color gold,
  ) {
    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionNotifier,
      builder: (context, pos, _) {
        final Duration total = (player.duration != null &&
                player.duration!.inMilliseconds > 0)
            ? player.duration!
            : song.duration;
        final int totalMs = total.inMilliseconds;
        final double rawRatio = totalMs > 0
            ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0;
        final double ratio = _draggingProgress ?? rawRatio;
        final Duration shownPos = _draggingProgress != null && totalMs > 0
            ? Duration(milliseconds: (_draggingProgress! * totalMs).round())
            : pos;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final double width = box.maxWidth;
                void updateFromDx(double dx) {
                  if (width <= 0) return;
                  setState(() {
                    _draggingProgress = (dx / width).clamp(0.0, 1.0);
                  });
                }

                void commitSeek(double dx) {
                  if (width <= 0 || totalMs <= 0) {
                    setState(() => _draggingProgress = null);
                    return;
                  }
                  final double targetRatio = (dx / width).clamp(0.0, 1.0);
                  setState(() => _draggingProgress = null);
                  player.seek(
                    Duration(milliseconds: (targetRatio * totalMs).round()),
                  );
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) => updateFromDx(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) =>
                      updateFromDx(d.localPosition.dx),
                  onHorizontalDragEnd: (_) {
                    if (_draggingProgress != null && totalMs > 0) {
                      final r = _draggingProgress!;
                      setState(() => _draggingProgress = null);
                      player.seek(Duration(milliseconds: (r * totalMs).round()));
                    }
                  },
                  onTapUp: (d) => commitSeek(d.localPosition.dx),
                  child: SizedBox(
                    height: 24,
                    width: width,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 1.6,
                          width: width,
                          color: cs.outlineVariant.withValues(alpha: 0.5),
                        ),
                        Container(
                          height: 2.2,
                          width: width * ratio,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [cs.primary, gold],
                            ),
                          ),
                        ),
                        Positioned(
                          left: (width * ratio - 5).clamp(0.0, width - 10),
                          child: Transform.rotate(
                            angle: math.pi / 4,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: cs.primary,
                                border: Border.all(color: gold, width: 1),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDuration(shownPos),
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 10.5,
                    letterSpacing: 1.0,
                  ),
                ),
                Text(
                  _formatDuration(total),
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 10.5,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _FullPlayerOrbitPainter extends CustomPainter {
  const _FullPlayerOrbitPainter({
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
    final double r1 = size.width * 0.48;
    final double r2 = size.width * 0.43;

    final Paint p1 = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = ink.withValues(alpha: isLight ? 0.24 : 0.28);
    final Paint p2 = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = gold.withValues(alpha: 0.52);

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r1),
      -math.pi * 0.78,
      math.pi * 1.35,
      false,
      p1,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r2),
      math.pi * 0.15,
      math.pi * 1.05,
      false,
      p2,
    );

    final Offset dot1 = Offset(
      c.dx + r1 * math.cos(-math.pi * 0.78),
      c.dy + r1 * math.sin(-math.pi * 0.78),
    );
    final Offset dot2 = Offset(
      c.dx + r2 * math.cos(math.pi * 1.20),
      c.dy + r2 * math.sin(math.pi * 1.20),
    );
    canvas.drawCircle(dot1, 3.2, Paint()..color = primary);
    canvas.drawCircle(dot2, 2.4, Paint()..color = gold);
  }

  @override
  bool shouldRepaint(covariant _FullPlayerOrbitPainter oldDelegate) =>
      oldDelegate.isLight != isLight ||
      oldDelegate.primary != primary ||
      oldDelegate.gold != gold ||
      oldDelegate.ink != ink;
}

class _CrystalPlayerIconBtn extends StatelessWidget {
  const _CrystalPlayerIconBtn({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 22,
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

class _CrystalFooterAction extends StatelessWidget {
  const _CrystalFooterAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
