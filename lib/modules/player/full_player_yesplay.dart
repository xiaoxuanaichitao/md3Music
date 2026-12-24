import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/layout/display_space.dart';
import '../../core/platform_capabilities.dart';
import '../../core/services/song_download_service.dart';
import '../../core/services/stem_separation_service.dart';
import '../../core/services/windows_window_controls.dart';
import '../../core/utils/artwork_color_extractor.dart';
import '../../core/utils/lyric_timeline.dart';
import '../../core/widgets/windows_caption_buttons.dart';
import '../../data/models/song.dart';
import '../../data/repositories/settings_repository.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/local_favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/add_to_playlist_dialog.dart';
import '../../widgets/apple_lyrics/models/lyric_line.dart';
import '../../widgets/apple_lyrics/parsers/lyric_parser_chain.dart';
import '../../widgets/apple_lyrics/utils/lyric_credit_filter.dart';
import '../../widgets/player_artwork_image.dart';
import 'audio_quality_dialog.dart';
import 'comment_compose_sheet.dart';
import 'comments_view.dart';
import 'dlna_cast_sheet.dart';
import 'full_player_route.dart';
import 'lyric_flight_batcher.dart';
import 'player_cover_morph.dart';
import 'player_lyrics_loader.dart';
import 'player_page_role.dart';
import 'sleep_timer_sheet.dart';
import 'song_info_page.dart';
import 'speed_picker_sheet.dart';

const _wine = Color(0xff4a1525);
const _ink = Color(0xff111317);
ThemeData _nightTheme(BuildContext context) {
  final family = Theme.of(context).textTheme.bodyMedium?.fontFamily;
  final base = ThemeData.dark();
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    textTheme: family == null ? base.textTheme : base.textTheme.apply(fontFamily: family),
  );
}
Color _white(double opacity) => Colors.white.withValues(alpha: opacity);
Color _black(double opacity) => Colors.black.withValues(alpha: opacity);

class YesPlayPlayerPage extends StatefulWidget {
  const YesPlayPlayerPage({super.key, this.dockMode = false});
  final bool dockMode;
  @override
  State<YesPlayPlayerPage> createState() => _YesPlayPlayerPageState();
}

class _YesPlayPlayerPageState extends State<YesPlayPlayerPage>
    with WidgetsBindingObserver {
  DraggablePlayerRoute<dynamic>? _dragRoute;
  double _dragDistance = 0;
  late final _batcher = LyricFlightBatcher(isHostMounted: () => mounted);
  late int _tab = !widget.dockMode && playerTabIndex.value == 3 ? 1 : 0;
  late bool _expanded = !widget.dockMode && playerTabIndex.value == 2;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _active = false;
  Color _color = _wine;
  String? _uri;
  Object? _track;
  int _generation = 0;
  List<LyricLine> _lines = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _foreground = state == AppLifecycleState.resumed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final role = PlayerPageRole.of(context);
    if (!widget.dockMode &&
        (role == PlayerPageRole.dragOverlay ||
            ModalRoute.of(context) is DraggablePlayerRoute)) {
      PlayerCoverMorphBus.instance
        ..textEligible = false
        ..coverSuppressed = true
        ..coverSuppressOwner = this;
    }
    if (_active != (role == PlayerPageRole.route)) {
      _active = role == PlayerPageRole.route;
      if (_active) {
        registerPlayerLyricsCommand(_openLyrics);
      } else {
        unregisterPlayerLyricsCommand(_openLyrics);
        _track = null;
        _generation++;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_active) unregisterPlayerLyricsCommand(_openLyrics);
    _batcher.dispose();
    final bus = PlayerCoverMorphBus.instance;
    if (identical(bus.coverSuppressOwner, this)) {
      bus
        ..coverSuppressed = false
        ..coverSuppressOwner = null;
    }
    super.dispose();
  }

  void _openLyrics() => _select(0, expanded: true);

  void _select(int tab, {bool? expanded}) {
    setState(() {
      _tab = tab;
      _expanded = expanded ?? _expanded;
    });
    if (!widget.dockMode && _active) {
      playerTabIndex.value = tab == 1
          ? 3
          : tab == 0 && _expanded
          ? 2
          : 1;
    }
  }

  Future<void> _extract(String uri) async {
    final color = await ArtworkColorExtractor.extract(uri);
    if (!mounted || _uri != uri) return;
    if (color == null) {
      setState(() => _color = _wine);
      return;
    }
    final hsl = HSLColor.fromColor(color);
    var tone = hsl
        .withAlpha(1)
        .withSaturation(hsl.saturation.clamp(.42, .78))
        .withLightness(hsl.lightness.clamp(.18, .32));
    while (tone.toColor().computeLuminance() > .14) {
      tone = tone.withLightness(tone.lightness - .01);
    }
    setState(() => _color = tone.toColor());
  }

  Future<void> _load(Song song, int generation) async {
    bool current() => mounted && _active && _generation == generation;
    if (!current()) return;
    try {
      await loadPlayerLyrics(
        context,
        song,
        isCurrent: current,
        onLyrics: (text, {translationText, romaText}) {
          if (!current()) return;
          final lines = LyricParserChain.parse(
            text,
            translationText: translationText,
            romaText: romaText,
          );
          setState(() {
            _lines = LyricCreditFilter.filterLines(lines);
            _loading = false;
          });
        },
      );
    } catch (_) {
      if (current()) setState(() => _loading = false);
    }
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
    _dragDistance = 0;
    if (route is! DraggablePlayerRoute) return;
    _dragRoute = route;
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
    if (route == null) {
      _dragDistance += details.delta.dy;
      return;
    }
    if (total == null || total <= 0) return;
    _dragDistance = math.max(
      0.0,
      _dragDistance + toDisplaySpaceDelta(context, details.delta).dy,
    );
    route.controller.value = (1.0 - _dragDistance / total).clamp(0.0, 1.0);
  }

  void _endDrag([DragEndDetails? details]) {
    final route = _dragRoute;
    _dragRoute = null;
    if (route == null) {
      if (details != null &&
          (_dragDistance > 80 || (details.primaryVelocity ?? 0) > 700)) {
        _collapse();
      }
      return;
    }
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
    final player = context.read<PlayerProvider>();
    final song = player.currentSong;
    // Song 的相等比较只看 id，同一首歌的元数据也可能稍后补齐。
    final track = context.select((PlayerProvider p) {
      final s = p.currentSong;
      return (
        s?.id,
        s?.albumAudioId,
        s?.title,
        s?.artist,
        s?.duration,
        s?.localPath,
        s?.isOnline,
        s?.isCloud,
      );
    });
    final (uri, _, playing, comments) = context.select((PlayerProvider p) {
      final s = p.currentSong;
      return (
        s?.artworkUri,
        s?.album,
        p.isPlaying,
        s != null && p.showsCommentsFor(s),
      );
    });
    if (_active && track != _track) {
      _track = track;
      final generation = ++_generation;
      _lines = const [];
      _loading = song != null;
      if (song != null) _batcher.schedule(() => _load(song, generation));
    }
    if (_active && uri != _uri) {
      _uri = uri;
      if (uri == null || uri.isEmpty) {
        _color = _wine;
      } else {
        _extract(uri);
      }
    }
    if (!comments && _tab == 1) {
      _tab = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tab == 0) _select(0);
      });
    }
    final motion =
        _foreground &&
        playing &&
        _active &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    return Theme(
      data: _nightTheme(context),
      child: TickerMode(
        enabled: motion,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedContainer(
              key: ValueKey(motion),
              duration: motion
                  ? const Duration(milliseconds: 850)
                  : Duration.zero,
              color: _color,
            ),
            Material(
              type: MaterialType.transparency,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 760;
                    final full = !wide && _tab == 0 && _expanded;
                    final inset = wide ? 40.0 : 12.0;
                    final windows =
                        isWindowsDesktop &&
                        !widget.dockMode &&
                        box.maxWidth >= 700;
                    return PopScope(
                      canPop: !full,
                      onPopInvokedWithResult: (popped, result) {
                        if (!popped && full) _select(0, expanded: false);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragStart: widget.dockMode
                            ? null
                            : _startDrag,
                        onVerticalDragUpdate: widget.dockMode
                            ? null
                            : _updateDrag,
                        onVerticalDragEnd: widget.dockMode ? null : _endDrag,
                        onVerticalDragCancel: widget.dockMode
                            ? null
                            : () => _endDrag(),
                        child: Column(
                          children: [
                            _tabs(box.maxHeight, wide, windows, comments),
                            Expanded(
                              child: song == null
                                  ? const Center(child: Text('暂无播放歌曲'))
                                  : _stage(context, player, song, wide, motion),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                inset,
                                8,
                                inset,
                                box.maxHeight < 500
                                    ? 6
                                    : wide
                                    ? 32
                                    : 16,
                              ),
                              child: _Controls(
                                song: song,
                                playing: playing,
                                collapse: widget.dockMode ? null : _collapse,
                                width: box.maxWidth,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs(double height, bool wide, bool windows, bool comments) =>
      SizedBox(
        height: height < 500
            ? 44
            : wide
            ? 84
            : 66,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (windows)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => WindowsWindowControls.startDrag(),
                  onDoubleTap: WindowsWindowControls.toggleMaximize,
                ),
              ),
            FittedBox(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, name) in ['正在播放', '评论', '队列'].indexed)
                    if (i != 1 || comments)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Semantics(
                          selected: _tab == i,
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(32),
                            onTap: () => _select(i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _tab == i ? Colors.white : _black(.22),
                                borderRadius: BorderRadius.circular(32),
                              ),
                              child: Text(
                                name,
                                style: TextStyle(
                                  color: _tab == i ? _ink : _white(.82),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            if (windows)
              const Positioned(
                right: 0,
                child: Row(
                  children: [
                    WindowsFullscreenCaptionButton(
                      height: 48,
                      foreground: Colors.white,
                    ),
                    WindowsCaptionButtonRow(
                      keyPrefix: 'player_window',
                      height: 48,
                      foreground: Colors.white,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _stage(
    BuildContext context,
    PlayerProvider player,
    Song song,
    bool wide,
    bool motion,
  ) {
    Widget pane;
    if (_tab == 1) {
      pane = CommentsView(
        key: ValueKey((song.id, song.albumAudioId)),
        songHash: song.id,
        song: song,
        albumAudioId: song.albumAudioId,
        artworkUri: song.artworkUri,
        isAmStyle: true,
        showComposer: false,
        floatingComposeButton: true,
        onReplyComment: (target) =>
            showCommentComposeSheet(context, song: song, target: target),
      );
    } else if (_tab == 2) {
      pane = const _Queue();
    } else {
      final preview = !wide && !_expanded;
      final lyrics = _Lyrics(
        player: player,
        lines: _lines,
        motion: motion,
        preview: preview,
        loading: _loading,
        expand: _openLyrics,
      );
      pane = wide
          ? lyrics
          : LayoutBuilder(
              builder: (context, b) {
                final side = math.min(
                  math.min(b.maxWidth * .64, 248.0),
                  b.maxHeight * .45,
                );
                return Column(
                  children: [
                    if (b.maxHeight >= 155)
                      if (preview && b.maxHeight >= 300) ...[
                        SizedBox(
                          height: side * 1.18,
                          child: Center(
                            child: _deck(song, side, false, motion),
                          ),
                        ),
                        _heading(song, false),
                      ] else
                        GestureDetector(
                          key: const ValueKey('yesplay-mini'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _select(0, expanded: false),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                SizedBox.square(
                                  dimension: 42,
                                  child: _art(song, 8),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _label(
                                    song.displayName,
                                    18,
                                    1,
                                    FontWeight.w900,
                                  ),
                                ),
                                const Icon(
                                  Icons.expand_more,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: lyrics,
                      ),
                    ),
                  ],
                );
              },
            );
    }
    final content = KeyedSubtree(
      key: ValueKey((_tab, !wide && _expanded)),
      child: pane,
    );
    final view = AnimatedSwitcher(
      duration: motion ? const Duration(milliseconds: 260) : Duration.zero,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: motion ? animation : const AlwaysStoppedAnimation(1.0),
        child: child,
      ),
      layoutBuilder: (current, outgoing) => Stack(
        fit: StackFit.expand,
        children: [
          if (motion)
            for (final previous in outgoing) IgnorePointer(child: previous),
          ?current,
        ],
      ),
      child: content,
    );
    if (!wide) return view;
    return Row(
      children: [
        Expanded(
          flex: 56,
          child: Padding(
            padding: const EdgeInsets.only(left: 40, right: 24),
            child: LayoutBuilder(
              builder: (context, b) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (b.maxHeight > 275) _heading(song, true),
                  Expanded(child: view),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          flex: 44,
          child: LayoutBuilder(
            builder: (context, b) {
              const tilt = math.pi / 30, bleed = 40 / 580;
              final side = math.min(
                b.maxHeight * .83,
                b.maxWidth /
                    (.5 - bleed + .5 * (math.cos(tilt) + math.sin(tilt))),
              );
              return Align(
                alignment: Alignment.centerRight,
                child: Transform.translate(
                  offset: Offset(side * bleed, 0),
                  child: _deck(song, side, true, motion),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _heading(Song song, bool wide) => Column(
    crossAxisAlignment: wide
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.center,
    children: [
      if (wide) ...[
        const SizedBox(height: 14),
        _label(
          song.album.isEmpty
              ? song.isOnline
                    ? '酷狗音乐'
                    : '本地音乐'
              : song.album,
          14,
          .65,
          FontWeight.w600,
        ),
        const SizedBox(height: 5),
      ],
      _label(song.displayName, 24, 1, FontWeight.w900),
      _label(song.artist, 16, .75, FontWeight.w600),
      if (wide)
        Container(
          width: 28,
          height: 2,
          color: _white(.35),
          margin: const EdgeInsets.symmetric(vertical: 16),
        ),
    ],
  );

  Widget _deck(Song song, double side, bool wide, bool motion) {
    final cover = Transform.rotate(
      key: ValueKey((song.id, song.artworkUri)),
      angle: (wide ? 6 : 4) * math.pi / 180,
      child: Container(
        width: side,
        height: side,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: _black(.48),
              blurRadius: 48,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: _art(song, 24),
      ),
    );
    return SizedBox.square(
      key: const ValueKey('yesplay-deck'),
      dimension: side,
      child: motion
          ? AnimatedSwitcher(
              duration: const Duration(milliseconds: 480),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: _slide,
              child: cover,
            )
          : cover,
    );
  }

  static Widget _slide(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(.18, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );
}

Widget _art(Song song, double radius) => ClipRRect(
  borderRadius: BorderRadius.circular(radius),
  child: PlayerArtworkImage(
    artworkUri: song.artworkUri,
    fallbackFilePath: song.localPath,
    isFill: true,
    backgroundColor: const Color(0xff652337),
    iconColor: Colors.white70,
  ),
);

Widget _label(String text, double size, double alpha, FontWeight weight) =>
    Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: size,
        color: _white(alpha),
        fontWeight: weight,
      ),
    );

class _Queue extends StatelessWidget {
  const _Queue();
  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerProvider>();
    final list = p.playlist;
    if (list.isEmpty) return const Center(child: Text('队列为空'));
    return ListView.builder(
      itemCount: list.length,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      itemBuilder: (context, i) {
        final s = list[i];
        return Material(
          color: i == p.currentIndex ? _white(.14) : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => p.playSongAt(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                children: [
                  SizedBox(width: 34, child: Text('${i + 1}')),
                  SizedBox.square(dimension: 42, child: _art(s, 9)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label(s.displayName, 16, 1, FontWeight.w800),
                        _label(s.artist, 13, .65, FontWeight.w500),
                      ],
                    ),
                  ),
                  Text(_time(s.duration)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Lyrics extends StatefulWidget {
  const _Lyrics({
    required this.player,
    required this.lines,
    required this.motion,
    required this.preview,
    required this.loading,
    required this.expand,
  });
  final PlayerProvider player;
  final List<LyricLine> lines;
  final bool motion, preview, loading;
  final VoidCallback expand;
  @override
  State<_Lyrics> createState() => _LyricsState();
}

class _LyricsState extends State<_Lyrics> {
  final _focus = GlobalKey();
  final _scroll = ScrollController();
  Timer? _resume;
  int _index = -1;
  bool _browsing = false;
  Size? _size;

  @override
  void initState() {
    super.initState();
    widget.player.positionNotifier.addListener(_sync);
    _index = _line();
  }

  @override
  void didUpdateWidget(_Lyrics old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      old.player.positionNotifier.removeListener(_sync);
      widget.player.positionNotifier.addListener(_sync);
    }
    if (old.lines != widget.lines || old.motion != widget.motion) {
      _index = _line();
      _follow();
    }
  }

  @override
  void dispose() {
    widget.player.positionNotifier.removeListener(_sync);
    _resume?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  int get _offsetMs =>
      (widget.player.currentSong?.isOnline == true
          ? SettingsRepository.lyricTimeOffsetMs.value
          : 0) +
      StemSeparationService.instance.latencyCompensationMs;

  int _line() {
    final ms = lyricDisplayPosition(
      widget.player.positionNotifier.value,
      offsetMs: _offsetMs,
    ).inMilliseconds;
    int lo = 0, hi = widget.lines.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (widget.lines[mid].startTime <= ms) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return math.max(0, lo - 1);
  }

  void _sync() {
    final i = _line();
    if (i == _index) return;
    setState(() => _index = i);
    _follow();
  }

  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _browsing || !_scroll.hasClients) return;
      final target = _focus.currentContext?.findRenderObject();
      if (target != null) {
        _scroll.position.ensureVisible(
          target,
          alignment: widget.preview ? 0.5 : 0.3,
          duration: widget.motion
              ? const Duration(milliseconds: 520)
              : Duration.zero,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  bool _browse(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null ||
        n is ScrollUpdateNotification && n.dragDetails != null ||
        n is UserScrollNotification && n.direction != ScrollDirection.idle) {
      _browsing = true;
      _resume?.cancel();
    }
    if (_browsing &&
        (n is ScrollEndNotification ||
            n is UserScrollNotification &&
                n.direction == ScrollDirection.idle)) {
      _resume?.cancel();
      _resume = Timer(const Duration(seconds: 3), () {
        if (mounted) {
          setState(() {
            _browsing = false;
            _follow();
          });
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: preview ? widget.expand : null,
      child: widget.lines.isEmpty
          ? Center(
              child: Text(
                widget.loading ? '正在加载歌词…' : '暂无歌词',
                style: TextStyle(color: _white(.65)),
              ),
            )
          : ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, .08, .86, 1],
              ).createShader,
              child: LayoutBuilder(
                builder: (context, b) {
                  if (_size != b.biggest) {
                    _size = b.biggest;
                    _follow();
                  }
                  return NotificationListener<ScrollNotification>(
                    onNotification: _browse,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: EdgeInsets.symmetric(vertical: b.maxHeight * .7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, line) in widget.lines.indexed)
                            GestureDetector(
                              key: i == _index ? _focus : null,
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                widget.player.seek(
                                  lyricSeekPosition(
                                    Duration(milliseconds: line.startTime),
                                    offsetMs: _offsetMs,
                                  ),
                                  forceNotify: true,
                                );
                                if (preview) widget.expand();
                              },
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: preview ? 8 : 13,
                                ),
                                child: Column(
                                  crossAxisAlignment: preview
                                      ? CrossAxisAlignment.center
                                      : CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.text,
                                      textAlign: preview
                                          ? TextAlign.center
                                          : TextAlign.start,
                                      style: TextStyle(
                                        height: 1.25,
                                        fontSize: i == _index
                                            ? (preview
                                                  ? 26
                                                  : b.maxWidth > 500
                                                  ? 36
                                                  : 32)
                                            : 19,
                                        fontWeight: i == _index
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        color: _white(i == _index ? 1 : .38),
                                      ),
                                    ),
                                    if (line.translation?.isNotEmpty == true)
                                      Text(
                                        line.translation!,
                                        textAlign: preview
                                            ? TextAlign.center
                                            : TextAlign.start,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: _white(
                                            i == _index ? 0.82 : 0.38,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

String _time(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

class _YesPlayProgressBlock extends StatefulWidget {
  const _YesPlayProgressBlock({super.key, required this.height});
  final double height;
  @override
  State<_YesPlayProgressBlock> createState() => _ProgressState();
}

class _ProgressState extends State<_YesPlayProgressBlock> {
  Duration? _drag;
  @override
  Widget build(BuildContext context) {
    final p = context.read<PlayerProvider>();
    final total = context.select(
      (PlayerProvider p) =>
          p.duration ?? p.currentSong?.duration ?? Duration.zero,
    );
    final end = total.inMilliseconds;
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, b) {
            Duration at(double x) => Duration(
              milliseconds: ((x / b.maxWidth).clamp(0, 1) * end).round(),
            );
            void seek(Duration d) {
              if (end > 0) p.seek(d, forceNotify: true);
            }

            return GestureDetector(
              key: const ValueKey('yesplay-progress'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => seek(at(d.localPosition.dx)),
              onHorizontalDragStart: (d) =>
                  setState(() => _drag = at(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) =>
                  setState(() => _drag = at(d.localPosition.dx)),
              onHorizontalDragCancel: () => setState(() => _drag = null),
              onHorizontalDragEnd: (_) {
                if (_drag != null) seek(_drag!);
                setState(() => _drag = null);
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: ColoredBox(
                  color: _black(.24),
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: p.positionNotifier,
                    builder: (context, value, _) {
                      final pos = _drag ?? value;
                      final fraction = end <= 0
                          ? 0.0
                          : (pos.inMilliseconds / end).clamp(0.0, 1.0);
                      Widget times(Color color) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: color,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: FittedBox(child: Text(_time(pos))),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: FittedBox(child: Text(_time(total))),
                              ),
                            ],
                          ),
                        ),
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRect(
                            clipper: _ProgressClip(fraction, false),
                            child: times(Colors.white),
                          ),
                          ExcludeSemantics(
                            child: ClipRect(
                              clipper: _ProgressClip(fraction, true),
                              child: ColoredBox(
                                color: Colors.white,
                                child: times(const Color(0xff0b0b0d)),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProgressClip extends CustomClipper<Rect> {
  const _ProgressClip(this.fraction, this.played);
  final double fraction;
  final bool played;
  @override
  Rect getClip(Size size) {
    final x = size.width * fraction;
    return Rect.fromLTRB(
      played ? 0 : x,
      0,
      played ? x : size.width,
      size.height,
    );
  }

  @override
  bool shouldReclip(_ProgressClip old) =>
      fraction != old.fraction || played != old.played;
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.song,
    required this.playing,
    required this.collapse,
    required this.width,
  });
  final Song? song;
  final bool playing;
  final VoidCallback? collapse;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.read<PlayerProvider>();
    final (shuffle, loop) = context.select(
      (PlayerProvider p) => (p.shuffleEnabled, p.loopMode),
    );
    final s = song;
    final favorite =
        s != null &&
        (s.isOnline
            ? context.watch<FavoritesProvider?>()?.isFavorite(s.id) ?? false
            : context.watch<LocalFavoritesProvider?>()?.isFavorite(s.id) ??
                  false);
    final single = width >= 600;
    final h = width >= 760
        ? 62.0
        : single
        ? 56.0
        : 50.0;
    final progress = _YesPlayProgressBlock(key: ValueKey(s?.id), height: h);
    return LayoutBuilder(
      builder: (context, b) {
        final gap = single ? 8.0 : math.min(8.0, b.maxWidth * .013);
        final side = single
            ? (width >= 760 ? 54.0 : 44.0)
            : math.min(50.0, (b.maxWidth - gap * 5) / 8.35);
        Widget icon(
          String label,
          IconData icon,
          VoidCallback? tap, {
          bool main = false,
          bool active = false,
          bool heart = false,
        }) => SizedBox(
          width: main ? side * 1.1 : side,
          height: h,
          child: Material(
            color: main
                ? Colors.transparent
                : active
                ? _white(.3)
                : _black(.24),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: IconButton(
              tooltip: label,
              padding: EdgeInsets.zero,
              onPressed: tap,
              icon: Icon(
                icon,
                size: math.min(side * .72, main ? 32 : 24),
                color: main
                    ? _ink
                    : heart
                    ? Colors.redAccent
                    : Colors.white,
              ),
            ),
          ),
        );
        final row = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: gap,
          children: [
            if (collapse != null)
              icon('收起播放页', Icons.keyboard_arrow_down_rounded, collapse),
            if (single) Expanded(child: progress),
            icon(
              shuffle ? '关闭随机播放' : '随机播放',
              Icons.shuffle_rounded,
              p.toggleShuffle,
              active: shuffle,
            ),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon(
                    '上一首',
                    Icons.skip_previous_rounded,
                    p.previous,
                    main: true,
                  ),
                  icon(
                    playing ? '暂停' : '播放',
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    playing ? p.pause : p.resume,
                    main: true,
                  ),
                  icon('下一首', Icons.skip_next_rounded, p.next, main: true),
                ],
              ),
            ),
            icon(
              switch (loop) {
                AppLoopMode.off => '顺序播放',
                AppLoopMode.one => '单曲循环',
                AppLoopMode.all => '列表循环',
              },
              loop == AppLoopMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              p.toggleLoopMode,
              active: loop != AppLoopMode.off,
            ),
            icon(
              favorite ? '取消收藏' : '收藏',
              favorite ? Icons.favorite : Icons.favorite_border,
              s == null
                  ? null
                  : () {
                      if (s.isOnline) {
                        context.read<FavoritesProvider?>()?.toggleFavorite(s);
                      } else {
                        context.read<LocalFavoritesProvider?>()?.toggleFavorite(
                          s.id,
                        );
                      }
                    },
              heart: favorite,
            ),
            icon(
              '更多操作',
              Icons.more_horiz_rounded,
              s == null ? null : () => _more(context, p, s),
            ),
          ],
        );
        return single
            ? row
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [progress, const SizedBox(height: 8), row],
              );
      },
    );
  }

  Future<void> _more(BuildContext context, PlayerProvider p, Song song) async {
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      backgroundColor: const Color(0xff1c1b20),
      isScrollControlled: true,
      builder: (sheet) {
        Widget item(IconData icon, String name, VoidCallback tap) => ListTile(
          leading: Icon(icon),
          title: Text(name),
          onTap: () => Navigator.pop(sheet, tap),
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (SongDownloadService.isDownloadable(song))
                  item(
                    Icons.download_rounded,
                    '下载歌曲',
                    () => SongDownloadService.showDownloadQualityDialog(
                      context,
                      song,
                    ),
                  ),
                item(
                  Icons.playlist_add,
                  '添加到歌单',
                  () => showAddToPlaylistDialog(context, song),
                ),
                item(
                  Icons.bedtime_outlined,
                  '定时关闭',
                  () => showSleepTimerSheet(context: context, player: p),
                ),
                item(
                  Icons.speed,
                  '播放速度',
                  () => showSpeedPickerDialog(
                    context: context,
                    currentSpeed: p.speed,
                    onSelected: p.setSpeed,
                  ),
                ),
                if (song.isOnline)
                  item(
                    Icons.equalizer,
                    '音质切换',
                    () => showAudioQualityDialog(
                      context: context,
                      qualities: kPlayerAudioQualities,
                      selected: p.audioQuality,
                      onSelected: p.setAudioQuality,
                    ),
                  ),
                item(
                  Icons.cast,
                  '投屏 / DLNA',
                  () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const DlnaCastSheet(),
                  ),
                ),
                item(
                  Icons.info_outline,
                  '歌曲信息',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SongInfoPage()),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (context.mounted) action?.call();
  }
}
