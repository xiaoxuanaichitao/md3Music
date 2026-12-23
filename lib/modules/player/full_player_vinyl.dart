import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/layout/display_space.dart';
import '../../core/platform_capabilities.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/song_download_service.dart';
import '../../core/services/stem_separation_service.dart';
import '../../core/services/windows_window_controls.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/utils/lyric_timeline.dart';
import '../../core/widgets/windows_caption_buttons.dart';
import '../../data/models/song.dart';
import '../../data/repositories/settings_repository.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/local_favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/kugou_api/comment_reply_target.dart';
import '../../widgets/add_to_playlist_dialog.dart';
import '../../widgets/apple_lyrics/apple_lyrics_view.dart';
import '../../widgets/apple_lyrics/layout/lyric_preferences.dart';
import '../../widgets/apple_lyrics/models/lyric_line.dart';
import '../../widgets/apple_lyrics/parsers/lyric_parser_chain.dart';
import '../../widgets/apple_lyrics/utils/lyric_credit_filter.dart';
import '../../widgets/flowing_background.dart';
import '../../widgets/flowing_background_palette.dart';
import '../../widgets/glass/glass_sheet.dart';
import '../../widgets/playback_hint_pills.dart';
import '../../widgets/playback_status_feedback.dart';
import '../../widgets/player_artwork_image.dart';
import '../../widgets/player_playlist_view.dart';
import '../../widgets/player_seek_bar.dart';
import '../../widgets/studio_motion/studio_motion.dart';
import 'audio_quality_dialog.dart';
import 'comment_compose_sheet.dart';
import 'comments_view.dart';
import 'full_player_route.dart';
import 'lyric_flight_batcher.dart';
import 'playback_center_sheet.dart';
import 'player_cover_morph.dart';
import 'player_lyrics_loader.dart';
import 'player_page_role.dart';
import 'sleep_timer_sheet.dart';
import 'speed_picker_sheet.dart';
import 'widgets/song_danmaku_host.dart';
import 'widgets/vinyl_turntable.dart';

ThemeData _studioTheme(Color accent) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    primary: accent,
    surface: const Color(0xFF171C28),
  ),
);

class VinylStudioFullPlayer extends StatefulWidget {
  const VinylStudioFullPlayer({super.key, this.dockMode = false});

  final bool dockMode;

  @override
  State<VinylStudioFullPlayer> createState() => _VinylStudioFullPlayerState();
}

class _VinylStudioFullPlayerState extends State<VinylStudioFullPlayer> {
  Color get _accent => Theme.of(context).colorScheme.primary;
  final _backgroundKey = GlobalKey();
  late final _batcher = LyricFlightBatcher(isHostMounted: () => mounted);
  late int _page = widget.dockMode ? 0 : (playerTabIndex.value - 1).clamp(0, 2);
  final _pager = GlobalKey<_VinylPagerState>();
  bool _selecting = false;
  bool _resumeAfterSeek = false;
  late bool _doubleTapToJump;
  DraggablePlayerRoute<dynamic>? _dragRoute;
  double _dragDistance = 0;

  Song? _track;
  String? _artwork;
  Color? _coverColor;
  int _generation = 0;
  bool _loading = false;
  List<LyricLine> _raw = const [];
  List<LyricLine> _lines = const [];
  bool _hasTranslation = false;
  bool _hasRoma = false;
  bool _interludeDots = false;
  (bool, String) _filter = (false, '');

  @override
  void initState() {
    super.initState();
    registerPlayerLyricsCommand(_openLyrics);
    LyricPreferences.instance.addListener(_onPreferences);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _doubleTapToJump =
        Provider.of<ThemeProvider?>(context)?.lyricDoubleTapToJump ?? false;
    final role = PlayerPageRole.of(context);
    final player = Provider.of<PlayerProvider>(context);
    final song = player.currentSong;
    if (_page == 2 && song != null && !player.showsCommentsFor(song)) {
      _page = 1;
      _selecting = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _page != 1) return;
        _pager.currentState?.goTo(1, animate: false);
        _publishPage();
      });
    }
    // 圆形唱片没有可与迷你栏交接的方形封面。只绘制面板变形。
    if (!widget.dockMode &&
        (role == PlayerPageRole.dragOverlay ||
            ModalRoute.of(context) is DraggablePlayerRoute)) {
      PlayerCoverMorphBus.instance
        ..textEligible = false
        ..coverSuppressed = true
        ..coverSuppressOwner = this;
    }
    if (role != PlayerPageRole.route) return;
    if (song?.artworkUri != _artwork) {
      _artwork = song?.artworkUri;
      if (_artwork?.isNotEmpty == true) {
        _extractColor(_artwork!);
      } else {
        _coverColor = null;
      }
    }
    final previous = _track;
    if (previous?.id == song?.id &&
        previous?.albumAudioId == song?.albumAudioId &&
        previous?.duration == song?.duration &&
        previous?.title == song?.title &&
        previous?.artist == song?.artist &&
        previous?.isOnline == song?.isOnline &&
        previous?.isCloud == song?.isCloud &&
        previous?.localPath == song?.localPath) {
      return;
    }
    _track = song;
    final generation = ++_generation;
    _applyLines(const []);
    _loading = song != null;
    if (song != null) {
      _batcher.schedule(() {
        if (mounted && generation == _generation) _loadLyrics(song, generation);
      });
    }
  }

  Future<void> _extractColor(String uri) async {
    // 与 FlowingBackground 共用在途请求和调色板缓存。
    final palette = await FlowingPaletteCache.instance.paletteFor(uri);
    if (mounted && uri == _artwork) {
      setState(() => _coverColor = palette.pigment(0));
    }
  }

  Future<void> _loadLyrics(Song song, int generation) async {
    bool current() => mounted && generation == _generation;
    try {
      await loadPlayerLyrics(
        context,
        song,
        isCurrent: current,
        onLyrics: (String text, {String? translationText, String? romaText}) {
          _batcher.schedule(() {
            if (!current()) return;
            final lines = LyricParserChain.parse(
              text,
              translationText: translationText,
              romaText: romaText,
            );
            setState(() {
              _loading = false;
              _applyLines(lines);
              _interludeDots =
                  LyricParserChain.detectFormat(text) != LyricFormat.lrc ||
                  lines.any((line) => line.hasWordTiming);
            });
          });
        },
      );
    } catch (_) {
      // 翻译补全失败时仍保留已显示的正文。
      if (current()) setState(() => _loading = false);
    }
  }

  void _applyLines(List<LyricLine> lines) {
    _selecting = false;
    _raw = lines;
    _lines = LyricCreditFilter.filterLines(lines);
    _filter = (LyricCreditFilter.enabled, LyricPreferences.instance.creditPattern);
    _hasTranslation = lines.any((l) => l.translation?.isNotEmpty == true);
    _hasRoma = lines.any((l) => l.roma?.isNotEmpty == true);
  }

  void _onPreferences() {
    final prefs = LyricPreferences.instance;
    if (_filter != (LyricCreditFilter.enabled, prefs.creditPattern)) {
      setState(() => _applyLines(_raw));
    }
  }

  @override
  void dispose() {
    unregisterPlayerLyricsCommand(_openLyrics);
    LyricPreferences.instance.removeListener(_onPreferences);
    _batcher.dispose();
    final bus = PlayerCoverMorphBus.instance;
    if (identical(bus.coverSuppressOwner, this)) {
      bus
        ..coverSuppressed = false
        ..coverSuppressOwner = null;
    }
    super.dispose();
  }

  void _openLyrics() => _goTo(1);

  void _goTo(int index) {
    if (index == 2) {
      final player = context.read<PlayerProvider>();
      final song = player.currentSong;
      if (song == null || !player.showsCommentsFor(song)) return;
    }
    final pager = _pager.currentState;
    if (pager == null) {
      _onPageChanged(index);
    } else {
      pager.goTo(index, animate: !MediaQuery.disableAnimationsOf(context));
    }
  }

  void _publishPage() {
    // 车机面板和跟手预览不覆盖全屏路由的页签。
    if (!widget.dockMode && PlayerPageRole.of(context) == PlayerPageRole.route) {
      playerTabIndex.value = _page + 1;
    }
  }

  void _onPageChanged(int index) {
    if (index == _page) return;
    setState(() {
      _page = index;
      _selecting = false;
    });
    _publishPage();
  }

  void _collapse() {
    if (widget.dockMode) return;
    final route = ModalRoute.of(context);
    if (route is DraggablePlayerRoute) {
      route.dismiss();
    } else {
      Navigator.maybeOf(context)?.maybePop();
    }
  }

  void _startDrag(DragStartDetails details) {
    final route = ModalRoute.of(context);
    if (route is! DraggablePlayerRoute) return;
    _dragRoute = route;
    _dragDistance = 0;
    final height = MediaQuery.sizeOf(context).height;
    final top = route.panelAnchorFor(height).top;
    route.beginDrag();
    route.controller.value = 1;
    route.topBarDragging = true;
    route.topBarDragTotal = top > 0 ? top : height;
  }

  void _updateDrag(DragUpdateDetails details) {
    final route = _dragRoute;
    final total = route?.topBarDragTotal;
    if (route == null || total == null || total <= 0) return;
    _dragDistance = math.max(
      0.0,
      _dragDistance + toDisplaySpaceDelta(context, details.delta).dy,
    );
    route.controller.value = (1.0 - _dragDistance / total).clamp(0.0, 1.0);
  }

  void _endDrag([DragEndDetails? details]) {
    final route = _dragRoute;
    _dragRoute = null;
    if (route == null) return;
    route.topBarDragging = false;
    if (details != null &&
        shouldExpandPlayer(
          dragDistance: _dragDistance,
          screenHeight: MediaQuery.sizeOf(context).height,
          velocity: details.primaryVelocity ?? 0,
          acceleration: 0,
        )) {
      route.dismiss();
    } else {
      route.settleToFull();
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final route = ModalRoute.of(context);
    final draggable = route is DraggablePlayerRoute && !widget.dockMode;
    final active = PlayerPageRole.of(context) == PlayerPageRole.route;
    final tint = _coverColor ?? _accent;
    final page = PopScope<Object?>(
      canPop: !draggable && !widget.dockMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && draggable) _collapse();
      },
      child: Material(
        color: const Color(0xff151217),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              key: _backgroundKey,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!reduced && active && song != null)
                    FlowingBackground(
                      artworkUrl: song.artworkUri,
                      isPlaying: player.isPlaying,
                      playingStream: AudioService().playingStream,
                    ),
                  AnimatedContainer(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 600),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          tint.withValues(alpha: 0.48),
                          const Color(0x681a1019),
                          const Color(0xc10e0c13),
                        ],
                      ),
                    ),
                  ),
                  const ColoredBox(color: Color(0x5009000a)),
                ],
              ),
            ),
            SafeArea(
              top: !widget.dockMode,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final wide = bounds.maxWidth >= 840;
                  final compact = bounds.maxHeight < 510;
                  if (widget.dockMode &&
                      song != null &&
                      bounds.maxHeight < 340) {
                    return _shortDock(player, song, bounds);
                  }
                  final content = Column(
                    children: [
                      _topBar(player, wide, bounds.maxWidth),
                      Expanded(
                        child: song == null
                            ? const Center(
                                child: Text(
                                  '暂无播放',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    flex: 45,
                                    child: _deck(player, song, wide, compact),
                                  ),
                                  if (wide)
                                    Expanded(
                                      flex: 55,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(8, 0, 32, 20),
                                        child: _rightPane(player, song),
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  );
                  // 窗口缩到极矮时保留全部操作，可滚动查看。
                  if (bounds.maxHeight < 340) {
                    return SingleChildScrollView(
                      child: SizedBox(height: 340, child: content),
                    );
                  }
                  if (!draggable) return content;
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onVerticalDragStart: _startDrag,
                    onVerticalDragUpdate: _updateDrag,
                    onVerticalDragEnd: _endDrag,
                    onVerticalDragCancel: _endDrag,
                    child: content,
                  );
                },
              ),
            ),
            if (player.resolveErrorForDisplay != null)
              const SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 48, 16, 0),
                    child: PlaybackStatusFeedback(amStyle: true),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return PlayerSystemUiScope(
      dragRoute: route is DraggablePlayerRoute ? route : null,
      forceMainStyle: widget.dockMode || !active,
      child: Theme(
        data: _studioTheme(_accent).copyWith(
          textTheme: Theme.of(context).textTheme.apply(
            bodyColor: Colors.white,
            displayColor: Colors.white,
          ),
        ),
        child: page,
      ),
    );
  }

  /// 底部车机面板最矮仅 140dp，传输键要在首屏可用。
  Widget _shortDock(PlayerProvider player, Song song, BoxConstraints bounds) {
    final controls = _controls(player, song, true);
    if (bounds.maxWidth >= 840) {
      return Row(
        children: [
          Expanded(
            flex: 45,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _title(player, song, mini: true, compact: true),
                  controls,
                  _topBar(player, true, bounds.maxWidth * 0.45 - 32),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 55,
            child: _page == 2 && bounds.maxHeight < 280
                ? SingleChildScrollView(
                    child: SizedBox(height: 280, child: _rightPane(player, song)),
                  )
                : _rightPane(player, song),
          ),
        ],
      );
    }
    final sideBySide = bounds.maxWidth >= 460;
    final info = SizedBox(
      height: switch (_page) {
        0 => sideBySide ? 90.0 : 48.0,
        1 => 130.0,
        _ => 260.0,
      },
      child: _pages(
        player,
        song,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(player, song, mini: true, compact: true),
            if (sideBySide) _preview(player, true),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SingleChildScrollView(
        child: Column(
          children: [
            if (sideBySide)
              Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 16),
                  Expanded(child: controls),
                ],
              )
            else ...[
              info,
              controls,
            ],
            _topBar(player, false, bounds.maxWidth - 24),
          ],
        ),
      ),
    );
  }

  Widget _topBar(PlayerProvider player, bool wide, double width) {
    final song = player.currentSong;
    final windows = isWindowsDesktop && !widget.dockMode;
    final captions = windows && width >= 400;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: windows ? (_) => WindowsWindowControls.startDrag() : null,
      onDoubleTap: windows ? WindowsWindowControls.toggleMaximize : null,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            if (widget.dockMode)
              const SizedBox(width: 44)
            else
              _icon('收起播放页', Icons.keyboard_arrow_down, _collapse),
            if (captions && width >= 640) const SizedBox(width: 178),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: !wide && song != null
                      ? _pageDots(player.showsCommentsFor(song))
                      : StudioShinyText(
                          active: player.isPlaying,
                          color: _accent,
                          child: Text(
                            'TAOTONE VINYL   ·   ${player.currentQualityLabel}',
                            style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            Builder(
              builder: (context) => _icon(
                '更多操作',
                Icons.more_horiz,
                song == null ? null : () => _openMoreActions(context),
              ),
            ),
            if (captions) ...[
              const WindowsFullscreenCaptionButton(height: 48, foreground: Colors.white),
              const WindowsCaptionButtonRow(
                keyPrefix: 'player_window',
                height: 48,
                foreground: Colors.white,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pageDots(bool hasComments) {
    const labels = ['切换到黑胶', '展开歌词', '歌曲评论'];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < (hasComments ? 3 : 2); i++)
          Semantics(
            selected: i == _page,
            child: IconButton(
              tooltip: labels[i],
              onPressed: () => _goTo(i),
              icon: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: ShapeDecoration(
                    color: i == _page ? _accent : Colors.white38,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _deck(PlayerProvider player, Song song, bool wide, bool compact) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: LayoutBuilder(
          builder: (context, box) {
            final inset = math.min(36.0, box.maxWidth * 0.07);
            final record = Padding(
              padding: EdgeInsets.symmetric(horizontal: inset),
              child: _recordView(player, song, compact, wide),
            );
            return Column(
              children: [
                Expanded(child: wide ? record : _pages(player, song, record)),
                Padding(
                  padding: EdgeInsets.fromLTRB(inset, 0, inset, compact ? 2 : 14),
                  child: _controls(player, song, compact),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _pages(PlayerProvider player, Song song, Widget record) {
    return _VinylPager(
      key: _pager,
      initialPage: _page,
      onChanged: _onPageChanged,
      children: [
        record,
        _lyrics(player, song),
        if (player.showsCommentsFor(song)) _commentsPage,
      ],
    );
  }

  Widget _rightPane(PlayerProvider player, Song song) {
    if (!player.showsCommentsFor(song)) return _lyrics(player, song);
    final showComments = _page == 2;
    Widget segment(int index, String label, bool selected) {
      return Semantics(
        selected: selected,
        child: TextButton(
          onPressed: () => _goTo(index),
          style: TextButton.styleFrom(
            foregroundColor: selected ? _accent : Colors.white70,
            backgroundColor: selected ? Colors.white12 : null,
            minimumSize: const Size(80, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(label),
        ),
      );
    }

    return Column(
      children: [
        Material(
          color: Colors.black26,
          shape: const StadiumBorder(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              segment(1, '歌词', !showComments),
              segment(2, '评论', showComments),
            ],
          ),
        ),
        Expanded(child: showComments ? _commentsPage : _lyrics(player, song)),
      ],
    );
  }

  // 隔离播放进度通知，同时接收同一首歌后补的专辑和封面信息。
  late final _commentsPage = Selector<PlayerProvider, Song?>(
    selector: (_, player) => player.currentSong,
    shouldRebuild: (previous, next) => !identical(previous, next),
    builder: (context, song, _) {
      if (song == null) return const SizedBox.shrink();
      return CommentsView(
        key: ValueKey((song.id, song.albumAudioId)),
        songHash: song.id,
        song: song,
        albumAudioId: song.albumAudioId,
        artworkUri: song.artworkUri,
        isAmStyle: true,
        showComposer: false,
        floatingComposeButton: true,
        onReplyComment: (target) => _openCommentCompose(context, song, target),
      );
    },
  );

  void _openCommentCompose(
    BuildContext context,
    Song song,
    CommentReplyTarget? target,
  ) {
    AppHaptics.lightImpact(HapticCategory.navigation);
    final player = context.read<PlayerProvider>();
    showCommentComposeSheet(
      context,
      song: song,
      target: target,
      onDanmakuSent: target == null && songDanmakuUsable(song)
          ? (text) =>
              SongDanmakuHost.deliverText(text, song.id, player.position)
          : null,
    );
  }

  Widget _recordView(PlayerProvider player, Song song, bool compact, bool wide) {
    return LayoutBuilder(
      key: const ValueKey('record'),
      builder: (context, box) {
        final sideBySide = !wide && compact && box.maxWidth >= 430;
        final info = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(player, song, mini: false, compact: compact),
            if (!wide) _preview(player, compact),
          ],
        );
        final record = Expanded(
          child: LayoutBuilder(
            builder: (_, bounds) => Center(
              child: _turntable(
                player,
                song,
                math.min(bounds.maxWidth, bounds.maxHeight),
                wide ? null : _openLyrics,
              ),
            ),
          ),
        );
        if (sideBySide) {
          return Row(children: [record, Expanded(flex: 2, child: info)]);
        }
        return Column(children: [record, info]);
      },
    );
  }

  Widget _turntable(
    PlayerProvider player,
    Song song,
    double size,
    VoidCallback? tap,
  ) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Colors.black38, blurRadius: 28, offset: Offset(0, 12)),
        ],
      ),
      child: VinylTurntable(
        isPlaying: player.isPlaying,
        onTap: tap,
        size: size,
        accentColor: _accent,
        artwork: PlayerArtworkImage(
          artworkUri: song.artworkUri,
          fallbackFilePath: song.localPath,
          isFill: true,
          iconSize: size * 0.16,
          backgroundColor: _accent.withValues(alpha: .14),
          iconColor: _accent,
        ),
      ),
    );
  }

  Widget _title(
    PlayerProvider player,
    Song song, {
    required bool mini,
    required bool compact,
  }) {
    final small = mini || compact;
    return SizedBox(
      height: compact ? 48 : 72,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: mini ? _openLyrics : null,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  if (mini) ...[
                    _turntable(player, song, compact ? 38 : 52, null),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _label(
                            song.displayName,
                            small ? 19 : 26,
                            Colors.white,
                            bold: true,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _label(song.artist, small ? 14 : 16, Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Builder(
            builder: (context) {
              final favorite = song.isOnline
                  ? context.watch<FavoritesProvider>().isFavorite(song.id)
                  : context.watch<LocalFavoritesProvider>().isFavorite(song.id);
              return StudioClickSpark(
                color: _accent,
                child: _icon(
                  favorite ? '取消收藏' : '收藏',
                  favorite ? Icons.favorite : Icons.favorite_border,
                  () {
                    if (song.isOnline) {
                      context.read<FavoritesProvider>().toggleFavorite(song);
                    } else {
                      context.read<LocalFavoritesProvider>().toggleFavorite(song.id);
                    }
                  },
                  color: favorite ? _accent : Colors.white,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _label(String text, double size, Color color, {bool bold = false}) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: size,
          height: 1.1,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }

  int get _offsetMs =>
      (_track?.isOnline == true ? SettingsRepository.lyricTimeOffsetMs.value : 0) +
      StemSeparationService.instance.latencyCompensationMs;

  int _lyricTime(Duration position) =>
      lyricDisplayPosition(position, offsetMs: _offsetMs).inMilliseconds;

  String get _placeholder => _loading ? '正在加载歌词…' : '暂无歌词';

  Widget _preview(PlayerProvider player, bool compact) {
    return InkWell(
      onTap: _openLyrics,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.only(top: compact ? 0 : 8),
        child: StudioMovingBorder(
          active: player.isPlaying,
          borderRadius: BorderRadius.circular(12),
          borderWidth: 0.85,
          baseColor: _accent.withValues(alpha: .14),
          glowColor: _accent,
          child: Container(
            height: compact ? 42 : 62,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x12ffffff),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ValueListenableBuilder<Duration>(
              valueListenable: player.positionNotifier,
              builder: (_, position, _) {
                if (_lines.isEmpty) return _label(_placeholder, 14, Colors.white70);
                final i = AppleLyricsView.findCurrentLineIndex(
                  _lines,
                  _lyricTime(position),
                );
                final next = i + 1 < _lines.length ? _lines[i + 1].text : '';
                return Column(
                  children: [
                    Expanded(child: _label(_lines[i].text, 15, _accent, bold: true)),
                    Expanded(child: _label(next, 13, Colors.white60)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _lyrics(PlayerProvider player, Song song) {
    if (_lines.isEmpty) {
      return Center(
        child: Text(_placeholder, style: const TextStyle(color: Colors.white70)),
      );
    }
    final prefs = LyricPreferences.instance;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AppleLyricsView(
            lines: _lines,
            currentTimeMs: 0,
            positionListenable: player.positionNotifier,
            adaptTimeMs: _lyricTime,
            isPlaying: player.isPlaying,
            playbackNotReady: player.isPlaybackNotReady,
            forceDarkBackground: true,
            enableInterludeDots: _interludeDots,
            doubleTapToJump: _doubleTapToJump,
            accentColor: _accent,
            backgroundSamplerKey: _backgroundKey,
            songBpm: song.bpm,
            onSeek: (ms) => player.seek(
              lyricSeekPosition(Duration(milliseconds: ms), offsetMs: _offsetMs),
              forceNotify: true,
            ),
            onSelectionActiveChanged: (active) {
              if (mounted && active != _selecting) {
                setState(() => _selecting = active);
              }
            },
          ),
        ),
        if (!_selecting && (_hasTranslation || _hasRoma))
          Positioned(
            right: 0,
            bottom: 0,
            child: ListenableBuilder(
              listenable: prefs,
              builder: (context, _) {
                Widget toggle(LyricDisplayMode mode, String label, IconData icon) {
                  final active = prefs.showTranslation && prefs.displayMode == mode;
                  return _icon(label, icon, () {
                    if (!active) prefs.setDisplayMode(mode);
                    prefs.setShowTranslation(!active);
                  }, color: active ? _accent : Colors.white70);
                }

                return Material(
                  color: Colors.black38,
                  shape: const StadiumBorder(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_hasTranslation)
                        toggle(LyricDisplayMode.translation, '翻译', Icons.translate),
                      if (_hasRoma)
                        toggle(LyricDisplayMode.roma, '罗马音', Icons.abc),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _icon(
    String tooltip,
    IconData icon,
    VoidCallback? action, {
    Color color = Colors.white,
    double size = 24,
  }) => SizedBox.square(
    dimension: 44,
    child: IconButton(
      tooltip: tooltip,
      onPressed: action,
      padding: EdgeInsets.zero,
      iconSize: size,
      icon: Icon(icon),
      color: color,
      disabledColor: Colors.white30,
    ),
  );

  Widget _controls(PlayerProvider player, Song song, bool compact) {
    final playing = player.isPlaying;
    final (mode, name) = player.shuffleEnabled
        ? (Icons.shuffle, '随机播放')
        : switch (player.loopMode) {
            AppLoopMode.off => (Icons.repeat_outlined, '顺序播放'),
            AppLoopMode.one => (Icons.repeat_one, '单曲循环'),
            AppLoopMode.all => (Icons.repeat, '列表循环'),
          };
    final diameter = compact ? 50.0 : 70.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([
            player.positionNotifier,
            player.crossfadeActiveNotifier,
            player.accompanyActiveNotifier,
            player.accompanyLoadingNotifier,
          ]),
          builder: (context, _) => PlayerSeekBar(
            position: player.positionNotifier.value,
            duration: player.duration ?? song.duration,
            isPlaying: playing,
            speed: player.speed,
            activeColor: _accent,
            inactiveColor: Colors.white24,
            labelColor: Colors.white70,
            showRemaining: true,
            labelRowHints: playerHintPillsFor(player, amStyle: true),
            climaxStart: song.climaxStart?.toDouble(),
            climaxEnd: song.climaxEnd?.toDouble(),
            onSeekStart: () {
              _resumeAfterSeek = player.isPlaying;
              if (_resumeAfterSeek) player.pauseForSeek();
            },
            onSeekEnd: (position) async {
              await player.seek(position, forceNotify: true);
              if (_resumeAfterSeek && player.currentSong?.id == song.id) {
                player.resume();
              }
            },
          ),
        ),
        SizedBox(height: compact ? 2 : 12),
        _buttonRow([
          _icon(
            name,
            mode,
            player.cyclePlayMode,
            color: player.shuffleEnabled || player.loopMode != AppLoopMode.off
                ? _accent
                : Colors.white60,
          ),
          _icon('上一首', Icons.skip_previous_rounded, player.previous, size: 36),
          StudioClickSpark(
            color: _accent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: _accent.withValues(alpha: .32), blurRadius: 22)],
              ),
              child: SizedBox.square(
                dimension: diameter,
                child: IconButton.filled(
                  tooltip: playing ? '暂停' : '播放',
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: const CircleBorder(),
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    backgroundColor: _accent,
                  ),
                  iconSize: diameter * 0.62,
                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  onPressed: playing ? player.pause : player.resume,
                ),
              ),
            ),
          ),
          _icon('下一首', Icons.skip_next_rounded, player.next, size: 36),
          Builder(
            builder: (context) =>
                _icon('播放列表', Icons.queue_music, () => openVinylQueue(context)),
          ),
        ]),
      ],
    );
  }

  Widget _buttonRow(List<Widget> buttons) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: math.max(264.0, box.maxWidth),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: buttons,
        ),
      ),
    ),
  );

  Future<void> _openMoreActions(BuildContext context) async {
    final action = await _studioSheet<VoidCallback>(context, (sheetContext) {
      final player = sheetContext.watch<PlayerProvider>();
      final song = player.currentSong;
      if (song == null) return const SizedBox.shrink();
      Widget item(
        IconData icon,
        String label,
        VoidCallback onTap, {
        String? detail,
        bool active = false,
      }) {
        return ListTile(
          leading: Icon(icon, color: active ? _accent : Colors.white70),
          title: Text(label, style: TextStyle(color: active ? _accent : Colors.white)),
          trailing: detail == null
              ? null
              : Text(detail, style: TextStyle(color: _accent)),
          onTap: () => Navigator.of(sheetContext).pop(onTap),
        );
      }

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            item(
              Icons.download_outlined,
              '下载歌曲',
              () => SongDownloadService.showDownloadQualityDialog(context, song),
            ),
            if (song.isOnline)
              item(
                Icons.playlist_add,
                '添加到歌单',
                () => showAddToPlaylistDialog(context, song),
              ),
            item(
              Icons.timer_outlined,
              '定时关闭',
              () => showSleepTimerSheet(context: context, player: player),
              active: player.isSleepTimerActive,
              detail: player.isSleepTimerActive ? '已开启' : null,
            ),
            item(
              Icons.speed,
              '播放速度',
              () => showSpeedPickerDialog(
                context: context,
                currentSpeed: player.speed,
                onSelected: player.setSpeed,
              ),
              detail: '${formatPlaybackSpeed(player.speed)}x',
              active: player.speed != 1,
            ),
            item(Icons.cast, '播放与输出', () => showPlaybackCenterSheet(context)),
            if (song.isOnline)
              item(
                Icons.equalizer,
                '音质切换',
                () => showAudioQualityDialog(
                  context: context,
                  qualities: kPlayerAudioQualities,
                  selected: player.audioQuality,
                  onSelected: player.setAudioQuality,
                ),
                detail: player.currentQualityLabel,
              ),
            if (player.showsCommentsFor(song))
              item(Icons.comment_outlined, '歌曲评论', () => _goTo(2)),
          ],
        ),
      );
    });
    if (context.mounted) action?.call();
  }
}

Future<T?> _studioSheet<T>(BuildContext context, WidgetBuilder builder) {
  final current = Theme.of(context);
  final theme = current.brightness == Brightness.dark
      ? current : _studioTheme(current.colorScheme.primary);
  return showGlassModalSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => Theme(
      data: theme,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Material(
            color: const Color(0xee1c1820),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: const ShapeDecoration(
                      color: Colors.white30,
                      shape: StadiumBorder(),
                    ),
                  ),
                  Flexible(child: Builder(builder: builder)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void openVinylQueue(BuildContext context) {
  _studioSheet<void>(
    context,
    (_) => const FractionallySizedBox(
      heightFactor: 0.78,
      child: _VinylQueue(),
    ),
  );
}

/// 宽屏不挂载分页器。回到窄屏时从当前页重建，避免恢复切换前的旧偏移。
class _VinylPager extends StatefulWidget {
  const _VinylPager({
    super.key,
    required this.initialPage,
    required this.children,
    required this.onChanged,
  });

  final int initialPage;
  final List<Widget> children;
  final ValueChanged<int> onChanged;

  @override
  State<_VinylPager> createState() => _VinylPagerState();
}

class _VinylPagerState extends State<_VinylPager> {
  late final _controller = PageController(
    initialPage: widget.initialPage,
    keepPage: false,
  );

  void goTo(int index, {required bool animate}) {
    if (!_controller.hasClients || index >= widget.children.length) return;
    if (animate) {
      _controller
          .animateToPage(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted &&
                _controller.hasClients &&
                _controller.page?.round() == index) {
              widget.onChanged(index);
            }
          });
    } else {
      _controller.jumpToPage(index);
      widget.onChanged(index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView(
    controller: _controller,
    onPageChanged: widget.onChanged,
    children: widget.children,
  );
}

/// 滚动控制器与托盘同寿命，避免关页动画尚未结束时被播放器释放。
class _VinylQueue extends StatefulWidget {
  const _VinylQueue();

  @override
  State<_VinylQueue> createState() => _VinylQueueState();
}

class _VinylQueueState extends State<_VinylQueue> {
  final _anchor = PlaylistScrollAnchor();
  final _key = GlobalKey<PlayerPlaylistViewState>();

  @override
  void dispose() {
    _anchor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _key.currentState?.exitEditModeIfActive() != true) {
          Navigator.of(context).pop();
        }
      },
      child: PlayerPlaylistView(
        key: _key,
        scrollAnchor: _anchor,
        useAmColors: true,
      ),
    );
  }
}
