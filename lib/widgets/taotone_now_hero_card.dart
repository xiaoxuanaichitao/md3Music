import 'dart:async';

import 'package:dpad/dpad.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/build_flags.dart';
import '../core/layout/adaptive_navigator.dart';
import '../data/models/song.dart';
import '../modules/player/full_player_route.dart';
import '../modules/player/player_controller.dart';
import '../modules/user/listen_stats_page.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'smart_artwork_image.dart';
import 'studio_motion/studio_motion.dart';

(String title, String subtitle) taoToneGreetingForHour(int hour) => switch (hour) {
  >= 5 && < 11 => ('晨光序曲', '用一首好歌，唤醒清晨的节拍'),
  >= 11 && < 17 => ('午后慢时光', '阳光与旋律，正好落在耳畔'),
  >= 17 && < 22 => ('暮色归途', '晚风轻拂，放一首陪你回家的歌'),
  _ => ('深夜星河', '夜色渐浓，耳机里依然灯火温柔'),
};

String taoTonePersonalGreeting(int hour, [String? username]) {
  final prefix = switch (hour) {
    >= 5 && < 11 => '早上好',
    >= 11 && < 14 => '中午好',
    >= 14 && < 18 => '下午好',
    >= 18 && < 23 => '晚上好',
    _ => '夜深了',
  };
  final name = username?.trim();
  return (name != null && name.isNotEmpty) ? '$prefix，$name' : prefix;
}

class TaoToneNowHeroCard extends StatefulWidget {
  const TaoToneNowHeroCard({super.key});

  @override
  State<TaoToneNowHeroCard> createState() => _TaoToneNowHeroCardState();
}

class _TaoToneNowHeroCardState extends State<TaoToneNowHeroCard> {
  late Timer _greetingTimer;

  @override
  void initState() {
    super.initState();
    _scheduleGreeting();
  }

  // 发现页可长期保活，只在下个时段开始时刷新。
  void _scheduleGreeting() {
    final now = DateTime.now();
    final hour = const [5, 11, 17, 22].firstWhere(
      (h) => h > now.hour,
      orElse: () => 5,
    );
    final day = hour > now.hour ? now.day : now.day + 1;
    final next = DateTime(now.year, now.month, day, hour);
    _greetingTimer = Timer(next.difference(now), () {
      setState(_scheduleGreeting);
    });
  }

  @override
  void dispose() {
    _greetingTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = StudioGlassPalette.of(context);
    final yesPlay = context.select<ThemeProvider?, bool>(
      (t) => t?.playerPageStyle == PlayerPageStyle.yesPlay,
    );
    return Selector<PlayerProvider, (Song?, bool)>(
      selector: (_, player) => (player.currentSong, player.isPlaying),
      shouldRebuild: (a, b) => !identical(a.$1, b.$1) || a.$2 != b.$2,
      builder: (context, playback, _) {
        final (song, playing) = playback;
        final actions = _actions(song, playing, yesPlay, p);
        return StudioGlareCard(
          child: StudioMovingBorder(
            key: ValueKey(song?.id),
            active: song != null && playing,
            baseColor: Colors.transparent,
            glowColor: p.accent,
            child: StudioGlassCard(
              emphasized: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(.85, -.12),
                    radius: 1.24,
                    colors: [
                      p.accent.withValues(alpha: p.dark ? .23 : .14),
                      p.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 480;
                    final size = (constraints.maxWidth * .34)
                        .clamp(88.0, 188.0).toDouble();
                    return Semantics(
                      container: true,
                      label: '桃音 · 此刻聆听',
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 16 : 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: _details(theme, song, playing,
                                    compact: compact,
                                    actions: compact ? null : actions),
                              ),
                              const SizedBox(width: 14),
                              _cover(song, size, p),
                            ]),
                            if (compact) actions,
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _details(
    ThemeData theme,
    Song? song,
    bool playing, {
    required bool compact,
    required Widget? actions,
  }) {
    final (title, subtitle) = taoToneGreetingForHour(DateTime.now().hour);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudioShinyText(
          active: song != null && playing,
          child: Text('桃音 STUDIO', style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          )),
        ),
        if (song == null) ...[
          const SizedBox(height: 6),
          Text(title, style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          )),
        ],
        const SizedBox(height: 12),
        Text(
          song?.displayName ?? subtitle,
          maxLines: song == null ? null : 2,
          overflow: song == null ? null : TextOverflow.ellipsis,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: theme.colorScheme.onSurface,
            fontSize: compact ? 20 : 26,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        if (song != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  playing ? '正在播放' : '上次聆听',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (actions != null) actions,
      ],
    );
  }

  void _openYesPlay() => openFullPlayer(context, yesPlay: true);

  Widget _cover(Song? song, double size, StudioGlassPalette p) {
    final radius = BorderRadius.circular(18);
    final art = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: p.accent.withValues(alpha: .24),
              blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: song == null
          ? StudioGlassCard(
              borderRadius: radius,
              child: Icon(Icons.music_note_rounded, color: p.accent, size: size * .48),
            )
          : ClipRRect(
              borderRadius: radius,
              child: SmartArtworkImage(
                songId: song.id,
                artworkUri: song.artworkUri,
                fallbackFilePath: song.localPath,
                size: size,
                borderRadius: 18,
              ),
            ),
    );
    if (song == null) return art;
    return _focus(
      Semantics(
        button: true,
        container: true,
        label: '打开播放页',
        child: StudioClickSpark(
          child: GestureDetector(onTap: _openYesPlay, child: art),
        ),
      ),
      _openYesPlay,
    );
  }

  Widget _actions(Song? song, bool playing, bool yesPlay, StudioGlassPalette p) {
    void archive() {
      AdaptiveNav.openDetail(
        context,
        (_) => const ListenStatsPage(initialSource: ListenStatsSource.local),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (song != null)
            _pill(
              p,
            playing ? '进入播放页' : '继续聆听',
              playing ? Icons.graphic_eq : Icons.play_arrow_rounded,
              playing
                ? _openYesPlay
                  : () => PlayerController.togglePlayPause(context),
            ),
          _pill(p, '听歌档案', Icons.insights_outlined, archive, tonal: true),
          if (song == null)
            _pill(
              p,
              'YesPlay 剧场',
              yesPlay ? Icons.check_rounded : Icons.album_outlined,
              () => context.read<ThemeProvider?>()?.setPlayerPageStyle(
                PlayerPageStyle.yesPlay,
              ),
              tonal: true,
            ),
        ],
      ),
    );
  }

  Widget _pill(
    StudioGlassPalette p,
    String label,
    IconData icon,
    VoidCallback onPressed, {
    bool tonal = false,
  }) {
    final style = FilledButton.styleFrom(
      backgroundColor: tonal ? p.cardFill : p.accent,
      foregroundColor: tonal ? p.accent : Theme.of(context).colorScheme.onPrimary,
      side: tonal ? BorderSide(color: p.border) : null,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      shape: const StadiumBorder(),
    );
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 6),
        Flexible(child: Text(label)),
      ],
    );
    return _focus(
      StudioClickSpark(
        child: tonal
            ? FilledButton.tonal(onPressed: onPressed, style: style, child: child)
            : FilledButton(onPressed: onPressed, style: style, child: child),
      ),
      onPressed,
    );
  }

  Widget _focus(Widget child, VoidCallback onSelect) => kTvBuild
      ? DpadFocusable(onSelect: onSelect, child: ExcludeFocus(child: child))
      : child;
}
