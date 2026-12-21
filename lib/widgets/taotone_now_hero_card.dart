import 'dart:async';

import 'package:dpad/dpad.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/build_flags.dart';
import '../core/layout/adaptive_navigator.dart';
import '../data/models/song.dart';
import '../modules/player/full_player_route.dart';
import '../modules/player/player_controller.dart';
import '../modules/player/widgets/vinyl_turntable.dart';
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
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final (tint, vinyl) = context.select<ThemeProvider, (Color, bool)>(
      (theme) => (
        theme.coverSeedColor ?? theme.effectiveSeedColor,
        theme.playerPageStyle == PlayerPageStyle.vinylStudio,
      ),
    );

    final surface = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(
            colors.primary.withValues(alpha: dark ? 0.10 : 0.06),
            colors.surfaceContainerLow,
          ),
          Color.alphaBlend(
            tint.withValues(alpha: dark ? 0.24 : 0.16),
            colors.surfaceContainerLow,
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: tint.withValues(alpha: dark ? 0.14 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Selector<PlayerProvider, (Song?, bool)>(
        selector: (_, player) => (player.currentSong, player.isPlaying),
        // Song 的 == 只比较 id，同曲补齐封面或歌手时也需要更新。
        shouldRebuild: (a, b) => !identical(a.$1, b.$1) || a.$2 != b.$2,
        builder: (context, playback, _) {
          final (song, playing) = playback;
          final actions = _actions(song, playing, vinyl);
          return StudioGlareCard(
            borderRadius: BorderRadius.circular(24),
            child: StudioMovingBorder(
              active: song != null && playing,
              borderRadius: BorderRadius.circular(24),
              baseColor: colors.onSurface.withValues(alpha: dark ? 0.12 : 0.08),
              glowColor: Color.lerp(tint, const Color(0xFFFFB59C), 0.32)!,
              child: DecoratedBox(
                decoration: surface,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 480;
                    final size = constraints.maxWidth >= 640
                        ? 128.0
                        : (constraints.maxWidth * 0.30).clamp(96.0, 112.0).toDouble();
                    final details = _details(
                      theme,
                      song,
                      playing,
                      compact: compact,
                      actions: compact ? null : actions,
                    );
                    return Semantics(
                      container: true,
                      label: '桃音 · 此刻聆听',
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 16 : 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: details),
                                const SizedBox(width: 12),
                                _record(song, playing, size, tint),
                              ],
                            ),
                            // 窄屏按钮可用整张卡片的宽度，字号增大时自然换行。
                            if (compact) actions,
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _details(
    ThemeData theme,
    Song? song,
    bool playing, {
    required bool compact,
    required Widget? actions,
  }) {
    final colors = theme.colorScheme;
    final (title, subtitle) = taoToneGreetingForHour(DateTime.now().hour);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                shape: const StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: StudioShinyText(
                  active: song != null && playing,
                  child: Text(
                    '桃音 STUDIO',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            ),
            Text(title, style: theme.textTheme.labelLarge),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          song?.displayName ?? subtitle,
          maxLines: song == null ? null : 2,
          overflow: song == null ? null : TextOverflow.ellipsis,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: colors.onSurface,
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
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  playing ? '正在播放' : '上次聆听',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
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

  Widget _record(Song? song, bool playing, double size, Color tint) {
    void open() => openFullPlayer(context);
    final record = RepaintBoundary(
      child: VinylTurntable(
        size: size,
        isPlaying: song != null && playing,
        accentColor: tint,
        onTap: song == null ? null : open,
        artwork: song == null
            ? const ColoredBox(
                color: Color(0xFFFFBAA6),
                child: Icon(Icons.album_outlined, color: Color(0xFF853D45)),
              )
            : SmartArtworkImage(
                songId: song.id,
                artworkUri: song.artworkUri,
                fallbackFilePath: song.localPath,
                size: size * 0.5,
                borderRadius: 0,
              ),
      ),
    );
    if (song == null) return record;
    return _focus(
      Semantics(button: true, label: '打开播放页', child: record),
      open,
    );
  }

  Widget _actions(Song? song, bool playing, bool vinyl) {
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
              playing ? '进入黑胶播放页' : '继续播放',
              playing ? Icons.graphic_eq : Icons.play_arrow_rounded,
              playing
                  ? () => openFullPlayer(context)
                  : () => PlayerController.togglePlayPause(context),
            ),
          _pill('听歌档案', Icons.insights_outlined, archive, tonal: song != null),
          if (song == null)
            _pill(
              '黑胶风格',
              vinyl ? Icons.check_rounded : Icons.album_outlined,
              () => context.read<ThemeProvider>().setPlayerPageStyle(
                PlayerPageStyle.vinylStudio,
              ),
              tonal: true,
            ),
        ],
      ),
    );
  }

  Widget _pill(
    String label,
    IconData icon,
    VoidCallback onPressed, {
    bool tonal = false,
  }) {
    final style = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
