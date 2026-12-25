import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../modules/player/full_player_route.dart';
import '../../modules/player/now_playing_bar.dart' show openDesktopQueueDrawer;
import '../../modules/player/player_volume_state.dart';
import '../../providers/car_mode_provider.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../smart_artwork_image.dart';
import 'studio_glass.dart';

bool studioWideShell(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 760 &&
    studioExpressiveSurfaceEnabled(context);

class StudioYesPlayRail extends StatelessWidget {
  const StudioYesPlayRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.onSettingsTap,
    this.avatarWidget,
  });
  final List<NavigationRailDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onSettingsTap;
  final Widget? avatarWidget;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tile(Widget icon, Widget label, bool selected, VoidCallback tap) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Tooltip(
            richMessage: label is Text
                ? TextSpan(
                    text: label.data ?? '',
                    children: [if (label.textSpan != null) label.textSpan!],
                  )
                : WidgetSpan(child: label),
            child: Semantics(
              selected: selected,
              button: true,
              child: Material(
                color: selected
                    ? cs.primary.withValues(alpha: .14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: tap,
                  hoverColor: cs.onSurface.withValues(alpha: .07),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: IconTheme.merge(
                        data: IconThemeData(
                          size: 23,
                          color: selected ? cs.primary : cs.onSurfaceVariant,
                        ),
                        child: icon,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    final navigation = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, d) in destinations.indexed)
          tile(
            i == selectedIndex ? d.selectedIcon : d.icon,
            d.label,
            i == selectedIndex,
            () => onDestinationSelected(i),
          ),
      ],
    );
    final brand = Container(
      width: 40,
      height: 40,
      margin: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: cs.primary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(Icons.music_note_rounded, color: cs.onPrimary),
    );
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onSettingsTap != null)
          tile(
            const Icon(Icons.settings_outlined),
            const Text('设置'),
            false,
            onSettingsTap!,
          ),
        ?avatarWidget,
        const SizedBox(height: 10),
      ],
    );
    return SizedBox(
      width: 72,
      child: LayoutBuilder(
        builder: (_, box) {
          if (box.maxHeight < 300) {
            return SingleChildScrollView(
              primary: false,
              child: Column(children: [brand, navigation, footer]),
            );
          }
          final inset = (onSettingsTap != null && avatarWidget != null)
              ? 114.0
              : 68.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              Align(alignment: Alignment.topCenter, child: brand),
              Padding(
                padding: EdgeInsets.symmetric(vertical: inset),
                child: Center(
                  child: SingleChildScrollView(
                    primary: false,
                    child: navigation,
                  ),
                ),
              ),
              Align(alignment: Alignment.bottomCenter, child: footer),
            ],
          );
        },
      ),
    );
  }
}

bool _visible(BuildContext c) =>
    c.select<CarModeProvider?, bool>((p) => p?.active ?? false) == false &&
    c.select<PlayerProvider?, bool>((p) => p?.currentSong != null);

class StudioYesPlayBody extends StatelessWidget {
  const StudioYesPlayBody({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final visible = _visible(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: visible ? 84 : 0),
          child: child,
        ),
        if (visible)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: StudioYesPlayPlayerBar(),
          ),
      ],
    );
  }
}

class StudioYesPlayPlayerBar extends StatefulWidget {
  const StudioYesPlayPlayerBar({super.key});
  @override
  State<StudioYesPlayPlayerBar> createState() => _BarState();
}

class _BarState extends State<StudioYesPlayPlayerBar> {
  double previousVolume = .7;
  @override
  Widget build(BuildContext context) {
    if (!_visible(context)) return const SizedBox.shrink();
    final player = context.read<PlayerProvider>();
    context.select<PlayerProvider, Object>(
      (p) => (
        p.currentSong,
        p.duration,
        p.isPlaying,
        p.shuffleEnabled,
        p.loopMode,
        PlayerVolumeState.of(p),
      ),
    );
    final song = player.currentSong!;
    final favorites = context.read<FavoritesProvider?>();
    final liked = context.select<FavoritesProvider?, bool>(
      (f) => f?.isFavorite(song.id) ?? false,
    );
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final volume = PlayerVolumeState.of(player);
    final muted = volume.value <= .001;
    Widget island(double width, Widget child) => Container(
      width: width,
      height: 60,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? const Color(0xf518181b) : const Color(0xf0ffffff),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .32 : .09),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: (dark ? Colors.white : Colors.black).withValues(alpha: .075),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    Widget button(
      String tip,
      IconData icon,
      VoidCallback? tap, {
      bool active = false,
      double size = 22,
      Color? color,
    }) => Tooltip(
      message: tip,
      child: InkWell(
        focusColor: Colors.transparent,
        onTap: tap,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            Center(
              child: Transform.translate(
                offset: Offset(0, active ? -2 : 0),
                child: Icon(
                  icon,
                  size: size,
                  color: color ?? (active ? cs.primary : cs.onSurface),
                ),
              ),
            ),
            if (active)
              Positioned(
                bottom: 6,
                child: Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final sideMargin = MediaQuery.sizeOf(context).width >= 840 ? 16.0 : 8.0;
    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        height: 88,
        child: Stack(
        alignment: Alignment.center,
        children: [
          const StudioBottomFeatherScrim(),
          Positioned(
            left: sideMargin,
            right: sideMargin,
            bottom: 14,
            height: 60,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final showVolume =
                        MediaQuery.sizeOf(context).width > 1040 &&
                        box.maxWidth >= 764;
                    final shortage = (710 - box.maxWidth).clamp(0.0, 38.0);
                    final buttonWidth = 48 - shortage / 5;
                    final transportWidth = 136 - 2 * shortage / 5;
                    final fixedControls =
                        transportWidth +
                        buttonWidth * 3 +
                        (showVolume ? 48 : 0) +
                        (showVolume ? 36 : 30);
                    final availableFlex =
                        (box.maxWidth - fixedControls).clamp(396.0, 760.0);
                    final track = (availableFlex * 0.44).clamp(206.0, 320.0);
                    final progress =
                        (availableFlex - track).clamp(190.0, 440.0);
                    final children = [
                      island(
                        track,
                        InkWell(
                          focusColor: Colors.transparent,
                          onTap: () => openFullPlayer(context),
                          child: Row(
                            children: [
                              const SizedBox(width: 8),
                              SmartArtworkImage(
                                artworkUri: song.artworkUri,
                                fallbackFilePath: song.localPath,
                                songId: song.id,
                                size: 44,
                                borderRadius: 13,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.32,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        song.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 42,
                                child: button(
                                  liked ? '取消喜欢' : '喜欢',
                                  liked
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  () => favorites?.toggleFavorite(song),
                                  size: 19,
                                  color: liked ? Colors.redAccent : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      island(progress, _Progress(player: player)),
                      island(
                        buttonWidth,
                        button(
                          '随机播放',
                          Icons.shuffle_rounded,
                          player.toggleShuffle,
                          active: player.shuffleEnabled,
                        ),
                      ),
                      island(
                        136 - 2 * shortage / 5,
                        Row(
                          children: [
                            Expanded(
                              child: button(
                                '上一首',
                                Icons.skip_previous_rounded,
                                player.previous,
                              ),
                            ),
                            Expanded(
                              child: button(
                                player.isPlaying ? '暂停' : '播放',
                                player.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                player.isPlaying
                                    ? player.pause
                                    : player.resume,
                                size: 34,
                              ),
                            ),
                            Expanded(
                              child: button(
                                '下一首',
                                Icons.skip_next_rounded,
                                player.next,
                              ),
                            ),
                          ],
                        ),
                      ),
                      island(
                        buttonWidth,
                        button(
                          '循环模式',
                          player.loopMode == AppLoopMode.one
                              ? Icons.repeat_one_rounded
                              : Icons.repeat_rounded,
                          player.toggleLoopMode,
                          active: player.loopMode != AppLoopMode.off,
                        ),
                      ),
                      island(
                        buttonWidth,
                        button(
                          '播放队列',
                          Icons.queue_music_rounded,
                          () => openDesktopQueueDrawer(context),
                        ),
                      ),
                      if (showVolume)
                        island(
                          48,
                          button(
                            muted ? '取消静音' : '静音',
                            muted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            volume.interactive
                                ? () {
                                    if (!muted) previousVolume = volume.value;
                                    volume.apply(
                                      player,
                                      muted ? previousVolume : 0,
                                      persist: true,
                                    );
                                  }
                                : null,
                          ),
                        ),
                    ];
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, item) in children.indexed) ...[
                            if (i > 0) const SizedBox(width: 6),
                            item,
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.player});
  final PlayerProvider player;
  String time(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final total = player.duration ?? player.currentSong!.duration;
    final ms = total.inMilliseconds;
    final cs = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) {
          void seek(Offset local) {
            if (ms <= 0) return;
            player.seek(
              Duration(
                milliseconds: (ms * (local.dx / box.maxWidth).clamp(0, 1))
                    .round(),
              ),
            );
          }

          return GestureDetector(
            key: const ValueKey('yesplay-bar-progress'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => seek(e.localPosition),
            onHorizontalDragStart: (e) => seek(e.localPosition),
            onHorizontalDragUpdate: (e) => seek(e.localPosition),
            child: ValueListenableBuilder<Duration>(
              valueListenable: player.positionNotifier,
              builder: (_, elapsed, _) => Stack(
                fit: StackFit.expand,
                children: [
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: ms <= 0
                        ? 0
                        : (elapsed.inMilliseconds / ms).clamp(0, 1),
                    child: ColoredBox(color: cs.primary.withValues(alpha: .24)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: FittedBox(child: Text(time(elapsed))),
                          ),
                          Flexible(child: FittedBox(child: Text(time(total)))),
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
    );
  }
}
