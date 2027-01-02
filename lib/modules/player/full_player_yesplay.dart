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
import '../../widgets/yesplay_lyric_preferences.dart';
import '../../widgets/yesplay_lyric_preferences_panel.dart';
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
import 'play_mode_picker_sheet.dart';
import 'player_blacklist_section.dart';
import 'speed_picker_sheet.dart';

const _wine = Color(0xff3e1824);
const _ink = Color(0xff111317);

ThemeData _nightTheme(BuildContext context) {
  final family = Theme.of(context).textTheme.bodyMedium?.fontFamily;
  final base = ThemeData.dark();
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    textTheme: family == null
        ? base.textTheme
        : base.textTheme.apply(fontFamily: family),
  );
}

Color _white(double opacity) => Colors.white.withValues(alpha: opacity);
Color _black(double opacity) => Colors.black.withValues(alpha: opacity);

BoxDecoration _atmosphereDecoration(Color base) {
  final hsl = HSLColor.fromColor(base);
  final glow = hsl
      .withHue((hsl.hue - 8) % 360)
      .withLightness((hsl.lightness + 0.07).clamp(0.11, 0.34))
      .withSaturation((hsl.saturation + 0.06).clamp(0.32, 0.78))
      .toColor();
  final deep = hsl
      .withHue((hsl.hue + 10) % 360)
      .withLightness((hsl.lightness - 0.08).clamp(0.04, 0.16))
      .withSaturation((hsl.saturation - 0.06).clamp(0.18, 0.56))
      .toColor();
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [glow, base, deep],
      stops: const [0.0, 0.48, 1.0],
    ),
  );
}

Color _coverAmbientGlow(Color base) {
  final hsl = HSLColor.fromColor(base);
  return hsl
      .withLightness((hsl.lightness + 0.16).clamp(0.22, 0.46))
      .withSaturation((hsl.saturation + 0.08).clamp(0.36, 0.82))
      .toColor()
      .withValues(alpha: 0.34);
}

class _YesPlayAtmosphere extends StatelessWidget {
  const _YesPlayAtmosphere({
    required this.color,
    required this.motion,
  });

  final Color color;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final duration = motion
        ? const Duration(milliseconds: 850)
        : Duration.zero;
    final hsl = HSLColor.fromColor(color);
    final primaryGlow = hsl
        .withLightness((hsl.lightness + 0.14).clamp(0.18, 0.40))
        .withSaturation((hsl.saturation + 0.08).clamp(0.36, 0.80))
        .toColor();
    final secondaryGlow = hsl
        .withHue((hsl.hue + 24) % 360)
        .withLightness((hsl.lightness + 0.08).clamp(0.12, 0.30))
        .withSaturation((hsl.saturation + 0.04).clamp(0.28, 0.72))
        .toColor();

    return RepaintBoundary(
      child: IgnorePointer(
        child: Stack(
          key: ValueKey(motion),
          fit: StackFit.expand,
          children: [
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: _atmosphereDecoration(color),
            ),
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: wide
                      ? const Alignment(-0.56, -0.18)
                      : const Alignment(0.0, -0.44),
                  radius: wide ? 0.92 : 0.96,
                  colors: [
                    primaryGlow.withValues(alpha: 0.34),
                    primaryGlow.withValues(alpha: 0.12),
                    primaryGlow.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.46, 1.0],
                ),
              ),
            ),
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: wide
                      ? const Alignment(0.76, 0.62)
                      : const Alignment(0.55, 0.72),
                  radius: wide ? 0.88 : 0.80,
                  colors: [
                    secondaryGlow.withValues(alpha: 0.22),
                    secondaryGlow.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 1.0],
                ),
              ),
            ),
            // 边缘柔和暗角与底部控栏衬底，保证歌词高对比可读性
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _black(0.14),
                    Colors.transparent,
                    Colors.transparent,
                    _black(0.30),
                  ],
                  stops: const [0.0, 0.18, 0.72, 1.0],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
  late PageController _pageController;
  bool _hasComments = true;
  bool? _lastWide;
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
    _pageController = PageController(initialPage: _tab == 1 ? 1 : 0);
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
    _pageController.dispose();
    final bus = PlayerCoverMorphBus.instance;
    if (identical(bus.coverSuppressOwner, this)) {
      bus
        ..coverSuppressed = false
        ..coverSuppressOwner = null;
    }
    super.dispose();
  }

  List<int> _tabOrder(bool comments) =>
      comments ? const [0, 1, 2] : const [0, 2];

  int _pageIndexForTab(int tab, bool comments) {
    final order = _tabOrder(comments);
    final idx = order.indexOf(tab);
    return idx < 0 ? 0 : idx;
  }

  void _openLyrics() => _select(0, expanded: true);

  void _syncExternalTab(int tab, bool expanded) {
    if (!widget.dockMode && _active) {
      playerTabIndex.value = tab == 1
          ? 3
          : tab == 0 && expanded
          ? 2
          : 1;
    }
  }

  void _select(int tab, {bool? expanded, bool animatePage = true}) {
    final nextExpanded = expanded ?? _expanded;
    setState(() {
      _tab = tab;
      _expanded = nextExpanded;
    });
    _syncExternalTab(tab, nextExpanded);
    if (animatePage && _pageController.hasClients) {
      final target = _pageIndexForTab(tab, _hasComments);
      final current = _pageController.page?.round();
      if (current != target) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _pageController.jumpToPage(target);
        } else {
          _pageController.animateToPage(
            target,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      }
    }
  }

  void _onCoverHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 260) return;
    final order = _tabOrder(_hasComments);
    final idx = order.indexOf(_tab);
    if (idx < 0) return;
    final nextIdx = velocity < 0 ? idx + 1 : idx - 1;
    if (nextIdx >= 0 && nextIdx < order.length) {
      _select(order[nextIdx]);
    }
  }

  void _onPageChanged(int pageIndex, bool comments) {
    final order = _tabOrder(comments);
    if (pageIndex < 0 || pageIndex >= order.length) return;
    final tab = order[pageIndex];
    if (tab == _tab) return;
    setState(() => _tab = tab);
    _syncExternalTab(tab, _expanded);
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
        .withSaturation(hsl.saturation.clamp(.36, .72))
        .withLightness(hsl.lightness.clamp(.16, .28));
    while (tone.toColor().computeLuminance() > .12) {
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
    _hasComments = comments;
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
        if (!mounted) return;
        _syncExternalTab(0, _expanded);
        if (_pageController.hasClients) _pageController.jumpToPage(0);
      });
    }
    final tickersActive =
        _foreground && _active && TickerMode.valuesOf(context).enabled;
    final motion =
        tickersActive && !MediaQuery.disableAnimationsOf(context);
    return Theme(
      data: _nightTheme(context),
      child: TickerMode(
        enabled: tickersActive,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _YesPlayAtmosphere(color: _color, motion: motion),
            Material(
              type: MaterialType.transparency,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 760;
                    final full = !wide && _tab == 0 && _expanded;
                    final hPad = wide
                        ? (box.maxWidth >= 1000 ? 32.0 : 22.0)
                        : 14.0;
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
                            if (windows)
                              _windowsBar()
                            else
                              SizedBox(height: wide ? 8 : 4),
                            Expanded(
                              child: song == null
                                  ? const Center(child: Text('暂无播放歌曲'))
                                  : _stage(
                                      context,
                                      player,
                                      song,
                                      wide,
                                      motion,
                                      comments,
                                      hPad,
                                      box.maxWidth,
                                    ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                hPad,
                                8,
                                hPad,
                                box.maxHeight < 500
                                    ? 6
                                    : wide
                                    ? 18
                                    : 12,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1680,
                                  ),
                                  child: _Controls(
                                    song: song,
                                    playing: playing,
                                    collapse: widget.dockMode
                                        ? null
                                        : _collapse,
                                    width: box.maxWidth,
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _windowsBar() => SizedBox(
    height: 40,
    width: double.infinity,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => WindowsWindowControls.startDrag(),
            onDoubleTap: WindowsWindowControls.toggleMaximize,
          ),
        ),
        const Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          child: Row(
            children: [
              WindowsFullscreenCaptionButton(
                height: 40,
                foreground: Colors.white,
              ),
              WindowsCaptionButtonRow(
                keyPrefix: 'player_window',
                height: 40,
                foreground: Colors.white,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _pagerDots(bool comments, {required bool wide}) {
    final tabs = [
      (0, '正在播放', '歌词', Icons.lyrics_rounded),
      if (comments) (1, '评论', '评论', Icons.mode_comment_rounded),
      (2, '队列', '队列', Icons.queue_music_rounded),
    ];
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final clampedScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.2);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(clampedScale),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _black(.24),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: _white(.14), width: 0.75),
          boxShadow: [
            BoxShadow(
              color: _black(.18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            key: const ValueKey('yesplay-pager-dots'),
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (idx, tab) in tabs.indexed) ...[
                if (idx > 0) const SizedBox(width: 2),
                _StageTabPill(
                  semanticsLabel: tab.$2,
                  title: tab.$3,
                  icon: tab.$4,
                  showIcon: wide,
                  selected: _tab == tab.$1,
                  disableAnimations: disableAnim,
                  onTap: () => _select(tab.$1),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stageHeader(
    BuildContext context,
    bool comments,
    double hPad,
    bool wide,
  ) {
    final bar = SizedBox(
      height: wide ? 36 : 34,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _pagerDots(comments, wide: wide),
          if (_tab == 0)
            Align(
              alignment: Alignment.centerRight,
              child: _lyricSettingsQuickButton(context),
            ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
      child: wide
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1680),
                child: bar,
              ),
            )
          : bar,
    );
  }

  Widget _lyricSettingsQuickButton(BuildContext context) => SizedBox(
    width: 38,
    height: 32,
    child: Material(
      key: const ValueKey('yesplay-lyric-settings-btn'),
      color: _black(.24),
      shape: StadiumBorder(
        side: BorderSide(color: _white(.15), width: 0.75),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: '歌词显示设置',
        padding: EdgeInsets.zero,
        hoverColor: _white(.10),
        highlightColor: _white(.08),
        splashColor: _white(.16),
        constraints: const BoxConstraints.tightFor(width: 38, height: 32),
        visualDensity: VisualDensity.compact,
        onPressed: () =>
            showYesPlayLyricPreferencesSheet(context, darkSurface: true),
        icon: const Icon(
          Icons.text_fields_rounded,
          size: 17,
          color: Colors.white,
        ),
      ),
    ),
  );

  Widget _stage(
    BuildContext context,
    PlayerProvider player,
    Song song,
    bool wide,
    bool motion,
    bool comments,
    double hPad,
    double viewportWidth,
  ) {
    if (_lastWide != wide) {
      _lastWide = wide;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;
        final target = _pageIndexForTab(_tab, _hasComments);
        if (_pageController.page?.round() != target) {
          _pageController.jumpToPage(target);
        }
      });
    }
    final preview = !wide && !_expanded;
    final lyrics = _Lyrics(
      player: player,
      lines: _lines,
      motion: motion,
      preview: preview,
      wide: wide,
      loading: _loading,
      expand: _openLyrics,
    );
    final commentsPane = _StagePaneSurface(
      wide: wide,
      hPad: hPad,
      child: Padding(
        padding: EdgeInsets.only(top: wide ? 4 : 2),
        child: CommentsView(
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
        ),
      ),
    );
    final queuePane = _StagePaneSurface(
      wide: wide,
      hPad: hPad,
      child: _Queue(wide: wide),
    );

    if (!wide) {
      final nowPlayingPane = LayoutBuilder(
        builder: (context, b) {
          final textScale = MediaQuery.textScalerOf(context)
              .scale(1.0)
              .clamp(1.0, 2.0);
          final side = math
              .min(
                math.min(b.maxWidth * .62, 232.0),
                math.max(96.0, b.maxHeight * .34 - (textScale - 1.0) * 28.0),
              )
              .clamp(96.0, 232.0)
              .toDouble();
          return Column(
            children: [
              if (b.maxHeight >= 150)
                if (preview && b.maxHeight >= 290) ...[
                  const SizedBox(height: 2),
                  Center(child: _deck(song, side, false, motion)),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _trackMeta(
                      song,
                      centered: true,
                      titleSize: 20,
                      subtitleSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                ] else
                  Padding(
                    padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 2),
                    child: Material(
                      key: const ValueKey('yesplay-mini'),
                      color: _black(.20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: _white(.11), width: 0.75),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _select(0, expanded: false),
                        hoverColor: _white(.06),
                        splashColor: _white(.10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: _white(.14),
                                    width: 0.5,
                                  ),
                                ),
                                child: _art(song, 9),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _label(
                                      song.displayName,
                                      15.5,
                                      1,
                                      FontWeight.w800,
                                    ),
                                    const SizedBox(height: 1),
                                    _label(
                                      song.artist,
                                      12,
                                      .72,
                                      FontWeight.w500,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.expand_more_rounded,
                                color: _white(.82),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: lyrics,
                ),
              ),
            ],
          );
        },
      );
      return Column(
        children: [
          _stageHeader(context, comments, hPad, false),
          const SizedBox(height: 2),
          Expanded(
            child: PageView(
              key: const ValueKey('yesplay-pager'),
              controller: _pageController,
              onPageChanged: (idx) => _onPageChanged(idx, comments),
              children: [
                nowPlayingPane,
                if (comments) commentsPane,
                queuePane,
              ],
            ),
          ),
        ],
      );
    }

    // Wide (Tablet / Desktop): Spacious YesPlayMusic golden layout.
    // Left column: straight full album artwork + tightly paired track title/artist.
    // Right column: full-height swipeable PageView (Lyrics <-> Comments <-> Queue).
    final ultraWide = viewportWidth >= 1360;
    final leftFlex = ultraWide ? 36 : 38;
    final rightFlex = 100 - leftFlex;
    final columnGap = ultraWide
        ? 36.0
        : viewportWidth >= 1000
        ? 32.0
        : 28.0;
    return Column(
      children: [
        _stageHeader(context, comments, hPad, true),
        const SizedBox(height: 4),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1680),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: leftFlex,
                      child: LayoutBuilder(
                        builder: (context, b) {
                          final showMeta = b.maxHeight >= 240;
                          final textScale = MediaQuery.textScalerOf(context)
                              .scale(1.0)
                              .clamp(1.0, 2.0);
                          final titleSize = b.maxWidth >= 380 ? 26.0 : 24.0;
                          final subtitleSize = 15.0;
                          final metaReserve = showMeta
                              ? (18.0 +
                                    (titleSize * 1.22 +
                                            6.0 +
                                            subtitleSize * 1.28) *
                                        textScale +
                                    8.0)
                              : 12.0;
                          final availableHeight = math.max(
                            0.0,
                            b.maxHeight - metaReserve,
                          );
                          final side = math
                              .min(b.maxWidth * 0.94, availableHeight)
                              .clamp(0.0, 500.0)
                              .toDouble();
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragEnd: _onCoverHorizontalDragEnd,
                            child: Center(
                              child: SizedBox(
                                width: side,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _deck(song, side, true, motion),
                                    if (showMeta) ...[
                                      const SizedBox(height: 18),
                                      _trackMeta(
                                        song,
                                        centered: false,
                                        titleSize: titleSize,
                                        subtitleSize: subtitleSize,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(width: columnGap),
                    Expanded(
                      flex: rightFlex,
                      child: PageView(
                        key: const ValueKey('yesplay-pager'),
                        controller: _pageController,
                        onPageChanged: (idx) => _onPageChanged(idx, comments),
                        children: [
                          lyrics,
                          if (comments) commentsPane,
                          queuePane,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _trackMeta(
    Song song, {
    required bool centered,
    double titleSize = 22,
    double subtitleSize = 14,
  }) {
    final title = song.displayName.trim();
    final album = song.album.trim();
    final showAlbum =
        album.isNotEmpty && album.toLowerCase() != title.toLowerCase();
    final align = centered ? TextAlign.center : TextAlign.start;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
            fontSize: titleSize,
            height: 1.2,
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: centered ? -0.2 : -0.35,
            shadows: [
              Shadow(
                color: _black(.24),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (showAlbum)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: song.artist,
                  style: TextStyle(
                    color: _white(.82),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: '  ·  ',
                  style: TextStyle(
                    color: _white(.40),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(
                  text: album,
                  style: TextStyle(
                    color: _white(.60),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: TextStyle(
              fontSize: subtitleSize,
              height: 1.25,
            ),
          )
        else
          Text(
            song.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: TextStyle(
              fontSize: subtitleSize,
              height: 1.25,
              color: _white(.78),
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  Widget _deck(Song song, double side, bool wide, bool motion) {
    final radius = wide ? 22.0 : 18.0;
    final cover = Container(
      key: ValueKey((song.id, song.artworkUri)),
      width: side,
      height: side,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: _black(.44),
            blurRadius: wide ? 44 : 32,
            spreadRadius: -4,
            offset: Offset(0, wide ? 20 : 14),
          ),
          BoxShadow(
            color: _black(.22),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
          if (wide)
            BoxShadow(
              color: _coverAmbientGlow(_color),
              blurRadius: 56,
              spreadRadius: -8,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _white(.18), width: 0.75),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_white(.10), Colors.transparent],
          stops: const [0.0, 0.24],
        ),
      ),
      child: _art(song, radius),
    );
    return SizedBox.square(
      key: const ValueKey('yesplay-deck'),
      dimension: side,
      child: motion
          ? AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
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
        child: ScaleTransition(
          scale: Tween(begin: .96, end: 1.0).animate(animation),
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
    backgroundColor: const Color(0xff522536),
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

class _StageTabPill extends StatefulWidget {
  const _StageTabPill({
    required this.semanticsLabel,
    required this.title,
    required this.icon,
    required this.showIcon,
    required this.selected,
    required this.disableAnimations,
    required this.onTap,
  });

  final String semanticsLabel;
  final String title;
  final IconData icon;
  final bool showIcon;
  final bool selected;
  final bool disableAnimations;
  final VoidCallback onTap;

  @override
  State<_StageTabPill> createState() => _StageTabPillState();
}

class _StageTabPillState extends State<_StageTabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final fg = selected ? Colors.white : _white(_hovered ? .90 : .66);
    return Semantics(
      label: widget.semanticsLabel,
      selected: selected,
      button: true,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: widget.disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: widget.showIcon ? 28 : 26,
            padding: EdgeInsets.symmetric(
              horizontal: widget.showIcon ? 13 : 11,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? _white(.22)
                  : _hovered
                  ? _white(.09)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: selected
                  ? Border.all(color: _white(.22), width: 0.75)
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showIcon) ...[
                  Icon(widget.icon, size: 13.5, color: fg),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: widget.showIcon ? 12.5 : 12.0,
                    height: 1.0,
                    color: fg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StagePaneSurface extends StatelessWidget {
  const _StagePaneSurface({
    required this.wide,
    required this.hPad,
    required this.child,
  });

  final bool wide;
  final double hPad;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = wide ? 22.0 : 18.0;
    return Container(
      margin: wide
          ? const EdgeInsets.only(top: 6, bottom: 4)
          : EdgeInsets.fromLTRB(hPad, 4, hPad, 2),
      decoration: BoxDecoration(
        color: _black(.18),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _white(.10), width: 0.75),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _Queue extends StatelessWidget {
  const _Queue({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerProvider>();
    final list = p.playlist;
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.queue_music_rounded,
              size: 40,
              color: _white(.34),
            ),
            const SizedBox(height: 10),
            Text(
              '队列为空',
              style: TextStyle(
                fontSize: 15,
                color: _white(.62),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    final currentIdx = p.currentIndex.clamp(0, list.length - 1);
    final isPlaying = p.isPlaying;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showAlbumCol = wide && constraints.maxWidth >= 560;
        final hInset = wide ? 16.0 : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hInset, wide ? 14 : 11, hInset, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.queue_music_rounded,
                    size: 17,
                    color: _white(.84),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '播放队列 · ${list.length} 首',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: wide ? 14.5 : 13.5,
                        color: _white(.92),
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _white(.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _white(.12), width: 0.5),
                    ),
                    child: Text(
                      '${currentIdx + 1} / ${list.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: _white(.78),
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 0.75, color: _white(.08)),
            Expanded(
              child: ListView.separated(
                itemCount: list.length,
                padding: EdgeInsets.fromLTRB(
                  wide ? 10 : 8,
                  8,
                  wide ? 10 : 8,
                  20,
                ),
                separatorBuilder: (context, index) => const SizedBox(height: 3),
                itemBuilder: (context, i) {
                  final s = list[i];
                  final isCurrent = i == p.currentIndex;
                  final album = s.album.trim();
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: isCurrent ? _white(.14) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: isCurrent
                          ? Border.all(color: _white(.20), width: 0.75)
                          : null,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        focusColor: Colors.transparent,
                        hoverColor: _white(.07),
                        splashColor: _white(.12),
                        highlightColor: _white(.06),
                        onTap: () => p.playSongAt(i),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 12 : 10,
                            vertical: wide ? 10 : 8.5,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: wide ? 32 : 28,
                                child: Center(
                                  child: isCurrent
                                      ? Icon(
                                          isPlaying
                                              ? Icons.graphic_eq_rounded
                                              : Icons.play_arrow_rounded,
                                          size: 18,
                                          color: Colors.white,
                                        )
                                      : Text(
                                          '${i + 1}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: _white(.48),
                                            fontWeight: FontWeight.w500,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: wide ? 46 : 42,
                                height: wide ? 46 : 42,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    wide ? 10 : 9,
                                  ),
                                  border: Border.all(
                                    color: _white(isCurrent ? .22 : .10),
                                    width: 0.5,
                                  ),
                                ),
                                child: _art(s, wide ? 10 : 9),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: showAlbumCol ? 6 : 1,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: _label(
                                            s.displayName,
                                            wide ? 15 : 14.5,
                                            isCurrent ? 1.0 : .94,
                                            isCurrent
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                          ),
                                        ),
                                        if (isCurrent && wide) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _white(.18),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              isPlaying ? '播放中' : '当前',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    _label(
                                      s.artist,
                                      12.5,
                                      isCurrent ? .78 : .60,
                                      FontWeight.w500,
                                    ),
                                  ],
                                ),
                              ),
                              if (showAlbumCol) ...[
                                const SizedBox(width: 16),
                                Expanded(
                                  flex: 4,
                                  child: Text(
                                    album,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: _white(isCurrent ? .64 : .46),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 12),
                              Text(
                                _time(s.duration),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _white(isCurrent ? .86 : .58),
                                  fontWeight: isCurrent
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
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
    required this.wide,
    required this.loading,
    required this.expand,
  });
  final PlayerProvider player;
  final List<LyricLine> lines;
  final bool motion, preview, wide, loading;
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
  Object? _lastPrefsSignature;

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

  void _follow({bool instant = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _browsing || !_scroll.hasClients) return;
      final target = _focus.currentContext?.findRenderObject();
      if (target != null) {
        _scroll.position.ensureVisible(
          target,
          alignment: widget.preview ? 0.24 : 0.28,
          duration: (widget.motion && !instant)
              ? const Duration(milliseconds: 500)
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

  String? _auxiliaryText(
    LyricLine line,
    YesPlayLyricPreferences prefs, {
    required bool hasTranslation,
    required bool hasRoma,
  }) {
    if (!prefs.showAuxiliary) return null;
    final effectiveMode =
        prefs.displayMode == YesPlayLyricDisplayMode.translation
        ? (hasTranslation
              ? YesPlayLyricDisplayMode.translation
              : YesPlayLyricDisplayMode.roma)
        : (hasRoma
              ? YesPlayLyricDisplayMode.roma
              : YesPlayLyricDisplayMode.translation);
    final raw = effectiveMode == YesPlayLyricDisplayMode.translation
        ? line.translation
        : line.roma;
    final trimmed = raw?.trim();
    return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
  }

  Widget _buildLyricRow({
    required int index,
    required LyricLine line,
    required YesPlayLyricPreferences prefs,
    required bool preview,
    required bool hasTranslation,
    required bool hasRoma,
    required double activeSize,
    required double idleSize,
    required double activeAuxSize,
    required double idleAuxSize,
    required double itemVerticalPad,
    required double auxTopGap,
    required CrossAxisAlignment crossAlign,
    required TextAlign textAlign,
    required TextStyle baseStyle,
    required Duration animDuration,
  }) {
    final isActive = index == _index;
    final auxText = _auxiliaryText(
      line,
      prefs,
      hasTranslation: hasTranslation,
      hasRoma: hasRoma,
    );
    final mainStyle = baseStyle.copyWith(
      height: prefs.lineSpacing,
      letterSpacing: isActive ? -0.3 : 0.0,
      fontSize: isActive ? activeSize : idleSize,
      fontWeight: isActive ? prefs.fontWeight : prefs.inactiveFontWeight,
      color: _white(isActive ? 1.0 : 0.42),
    );
    final auxStyle = baseStyle.copyWith(
      height: prefs.lineSpacing,
      fontSize: isActive ? activeAuxSize : idleAuxSize,
      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
      color: _white(isActive ? 0.82 : 0.34),
    );
    return GestureDetector(
      key: isActive ? _focus : null,
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _browsing = false;
        _resume?.cancel();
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
        padding: EdgeInsets.symmetric(vertical: itemVerticalPad),
        child: Column(
          crossAxisAlignment: crossAlign,
          children: [
            AnimatedDefaultTextStyle(
              duration: animDuration,
              curve: Curves.easeOutCubic,
              style: mainStyle,
              textAlign: textAlign,
              child: Builder(
                builder: (context) => Text(
                  line.text,
                  textAlign: textAlign,
                  style: DefaultTextStyle.of(context).style,
                ),
              ),
            ),
            if (auxText != null)
              Padding(
                padding: EdgeInsets.only(top: auxTopGap),
                child: AnimatedDefaultTextStyle(
                  duration: animDuration,
                  curve: Curves.easeOutCubic,
                  style: auxStyle,
                  textAlign: textAlign,
                  child: Builder(
                    builder: (context) => Text(
                      auxText,
                      textAlign: textAlign,
                      style: DefaultTextStyle.of(context).style,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final prefs = YesPlayLyricPreferences.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: preview ? widget.expand : null,
      child: widget.lines.isEmpty
          ? Center(
              child: Text(
                widget.loading ? '正在加载歌词…' : '暂无歌词',
                style: TextStyle(fontSize: 16, color: _white(.65)),
              ),
            )
          : AnimatedBuilder(
              animation: prefs,
              builder: (context, _) {
                final prefsSignature = (
                  prefs.fontSize,
                  prefs.lineSpacing,
                  prefs.fontWeight,
                  prefs.alignment,
                  prefs.showAuxiliary,
                  prefs.displayMode,
                );
                final prefsChanged =
                    _lastPrefsSignature != null &&
                    _lastPrefsSignature != prefsSignature;
                _lastPrefsSignature = prefsSignature;
                if (prefsChanged) {
                  _follow(instant: true);
                }
                final animDuration = (!widget.motion || prefsChanged)
                    ? Duration.zero
                    : const Duration(milliseconds: 240);

                final activeSize = prefs.activeFontSizeFor(
                  wide: widget.wide,
                  preview: preview,
                );
                final idleSize = prefs.idleFontSizeFor(
                  wide: widget.wide,
                  preview: preview,
                );
                final activeAuxSize = prefs.auxiliaryFontSizeFor(
                  wide: widget.wide,
                  preview: preview,
                  isActive: true,
                );
                final idleAuxSize = prefs.auxiliaryFontSizeFor(
                  wide: widget.wide,
                  preview: preview,
                  isActive: false,
                );
                final alignCenter =
                    prefs.alignment == YesPlayLyricAlignment.center;
                final crossAlign = alignCenter
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start;
                final textAlign =
                    alignCenter ? TextAlign.center : TextAlign.start;
                final itemVerticalPad = preview
                    ? (activeSize * 0.18 + (prefs.lineSpacing - 1.0) * 4.0)
                          .clamp(5.0, 14.0)
                    : (activeSize * 0.22 + (prefs.lineSpacing - 1.0) * 6.0)
                          .clamp(7.0, 22.0);
                final auxTopGap = (activeSize * 0.12).clamp(3.0, 8.0);
                final hasTranslation = widget.lines.any(
                  (l) => l.translation?.trim().isNotEmpty == true,
                );
                final hasRoma = widget.lines.any(
                  (l) => l.roma?.trim().isNotEmpty == true,
                );
                final baseStyle = DefaultTextStyle.of(context).style;

                return ShaderMask(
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
                    stops: [0.0, 0.05, 0.90, 1.0],
                  ).createShader,
                  child: LayoutBuilder(
                    builder: (context, b) {
                      if (_size != b.biggest) {
                        _size = b.biggest;
                        _follow();
                      }
                      final topPad = b.maxHeight * (preview ? 0.14 : 0.18);
                      final bottomPad = b.maxHeight * (preview ? 0.22 : 0.28);
                      return NotificationListener<ScrollNotification>(
                        onNotification: _browse,
                        child: SingleChildScrollView(
                          controller: _scroll,
                          padding: EdgeInsets.only(
                            top: topPad,
                            bottom: bottomPad,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, line) in widget.lines.indexed)
                                _buildLyricRow(
                                  index: i,
                                  line: line,
                                  prefs: prefs,
                                  preview: preview,
                                  hasTranslation: hasTranslation,
                                  hasRoma: hasRoma,
                                  activeSize: activeSize,
                                  idleSize: idleSize,
                                  activeAuxSize: activeAuxSize,
                                  idleAuxSize: idleAuxSize,
                                  itemVerticalPad: itemVerticalPad,
                                  auxTopGap: auxTopGap,
                                  crossAlign: crossAlign,
                                  textAlign: textAlign,
                                  baseStyle: baseStyle,
                                  animDuration: animDuration,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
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
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.read<PlayerProvider>();
    final total = context.select(
      (PlayerProvider p) =>
          p.duration ?? p.currentSong?.duration ?? Duration.zero,
    );
    final end = total.inMilliseconds;
    final radius = widget.height >= 54 ? 20.0 : 18.0;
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

            final activeBorderAlpha = _drag != null
                ? 0.34
                : _hovered
                ? 0.22
                : 0.14;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) {
                if (!_hovered) setState(() => _hovered = true);
              },
              onExit: (_) {
                if (_hovered) setState(() => _hovered = false);
              },
              child: GestureDetector(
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
                child: Container(
                  decoration: BoxDecoration(
                    color: _black(_hovered || _drag != null ? .30 : .25),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: _white(activeBorderAlpha),
                      width: 0.75,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: p.positionNotifier,
                    builder: (context, value, _) {
                      final pos = _drag ?? value;
                      final fraction = end <= 0
                          ? 0.0
                          : (pos.inMilliseconds / end).clamp(0.0, 1.0);
                      Widget times(Color color) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: color,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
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
                            child: times(_white(.92)),
                          ),
                          ExcludeSemantics(
                            child: ClipRect(
                              clipper: _ProgressClip(fraction, true),
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFFFFFFFF),
                                      Color(0xFFF0F2F6),
                                    ],
                                  ),
                                ),
                                child: SizedBox.expand(),
                              ),
                            ),
                          ),
                          ExcludeSemantics(
                            child: ClipRect(
                              clipper: _ProgressClip(fraction, true),
                              child: times(const Color(0xff0b0b0d)),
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
    final (shuffle, loop, heartbeat) = context.select(
      (PlayerProvider p) => (p.shuffleEnabled, p.loopMode, p.heartbeatEnabled),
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
        ? 60.0
        : single
        ? 54.0
        : 50.0;
    final progress = _YesPlayProgressBlock(key: ValueKey(s?.id), height: h);
    return LayoutBuilder(
      builder: (context, b) {
        final gap = single ? 8.0 : math.min(8.0, b.maxWidth * .013);
        final side = single
            ? (width >= 760 ? 54.0 : 44.0)
            : math.min(50.0, (b.maxWidth - gap * 5) / 8.35);
        final radius = h >= 54 ? 20.0 : 18.0;
        Widget icon(
          String label,
          IconData icon,
          VoidCallback? tap, {
          VoidCallback? onLongPress,
          bool main = false,
          bool active = false,
          bool heart = false,
        }) {
          final bgColor = main
              ? Colors.transparent
              : heart
              ? Colors.redAccent.withValues(alpha: 0.18)
              : active
              ? _white(.22)
              : _black(.25);
          final borderColor = heart
              ? Colors.redAccent.withValues(alpha: 0.34)
              : active
              ? _white(.28)
              : _white(.12);
          final buttonWidget = IconButton(
            tooltip: label,
            padding: EdgeInsets.zero,
            hoverColor: main ? _black(.07) : _white(.10),
            highlightColor: main ? _black(.10) : _white(.08),
            splashColor: main ? _black(.12) : _white(.16),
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
          );
          return SizedBox(
            width: main ? side * 1.1 : side,
            height: h,
            child: Material(
              color: bgColor,
              shape: main
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius),
                    )
                  : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius),
                      side: BorderSide(color: borderColor, width: 0.75),
                    ),
              clipBehavior: Clip.antiAlias,
              child: onLongPress == null
                  ? buttonWidget
                  : GestureDetector(
                      onLongPress: onLongPress,
                      onSecondaryTap: onLongPress,
                      child: buttonWidget,
                    ),
            ),
          );
        }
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
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: _black(.24),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(radius),
                clipBehavior: Clip.antiAlias,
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
            ),
            icon(
              heartbeat
                  ? '心动模式（长按直选）'
                  : switch (loop) {
                      AppLoopMode.off => '顺序播放（长按直选）',
                      AppLoopMode.one => '单曲循环（长按直选）',
                      AppLoopMode.all => '列表循环（长按直选）',
                    },
              heartbeat
                  ? Icons.favorite_rounded
                  : loop == AppLoopMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              heartbeat ? () => p.setHeartbeat(false) : p.toggleLoopMode,
              onLongPress: () => showPlayModePickerSheet(
                context: context,
                currentMode: p.currentPlayMode,
                onSelected: p.selectPlayMode,
              ),
              active: heartbeat || loop != AppLoopMode.off,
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
      useRootNavigator: true,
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
                item(
                  Icons.text_fields_rounded,
                  '歌词显示设置',
                  () => showYesPlayLyricPreferencesSheet(
                    context,
                    darkSurface: true,
                  ),
                ),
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
                if (canBlacklistSong(song))
                  item(
                    Icons.block_rounded,
                    '拉黑歌曲 / 歌手',
                    () => showPlayerBlacklistSheet(
                      context: context,
                      song: song,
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
                    useRootNavigator: true,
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
