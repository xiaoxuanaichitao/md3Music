import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../modules/player/full_player_route.dart';
import '../../modules/player/now_playing_bar.dart' show openDesktopQueueDrawer;
import '../../modules/player/play_mode_picker_sheet.dart';
import '../../modules/player/player_volume_state.dart';
import '../../providers/car_mode_provider.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../smart_artwork_image.dart';
import 'studio_glass.dart';

bool studioWideShell(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 760 &&
    studioExpressiveSurfaceEnabled(context);

Color studioYesPlayRailSurface(BuildContext context) {
  final palette = StudioGlassPalette.of(context);
  return palette.dark
      ? Color.alphaBlend(Colors.white.withValues(alpha: .028), palette.canvasBase)
      : Color.alphaBlend(
          Colors.black.withValues(alpha: .014),
          palette.canvasBase,
        );
}

Color studioYesPlayChromeHairline(BuildContext context) =>
    Theme.of(context).colorScheme.brightness == Brightness.dark
        ? Colors.white.withValues(alpha: .075)
        : Colors.black.withValues(alpha: .06);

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
    final dark = cs.brightness == Brightness.dark;
    final railSurface = studioYesPlayRailSurface(context);
    final hairline = studioYesPlayChromeHairline(context);
    Widget tile(Widget icon, Widget label, bool selected, VoidCallback tap) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (selected)
                  Positioned(
                    left: 3,
                    child: Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Tooltip(
                  richMessage: label is Text
                      ? TextSpan(
                          text: label.data ?? '',
                          children: [
                            if (label.textSpan != null) label.textSpan!,
                          ],
                        )
                      : WidgetSpan(child: label),
                  child: Semantics(
                    selected: selected,
                    button: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        color: selected
                            ? cs.primary.withValues(alpha: dark ? .20 : .13)
                            : Colors.transparent,
                        border: selected
                            ? Border.all(
                                color: cs.primary.withValues(
                                  alpha: dark ? .28 : .18,
                                ),
                              )
                            : null,
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        borderRadius: BorderRadius.circular(15),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: tap,
                          hoverColor: cs.onSurface.withValues(
                            alpha: dark ? .08 : .055,
                          ),
                          splashColor: cs.primary.withValues(alpha: .10),
                          child: SizedBox.square(
                            dimension: 48,
                            child: Center(
                              child: IconTheme.merge(
                                data: IconThemeData(
                                  size: 22.5,
                                  color: selected
                                      ? cs.primary
                                      : cs.onSurfaceVariant.withValues(
                                          alpha: dark ? .88 : .82,
                                        ),
                                ),
                                child: icon,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cs.primary,
            Color.alphaBlend(Colors.black.withValues(alpha: .16), cs.primary),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: dark ? .30 : .20),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(Icons.music_note_rounded, color: cs.onPrimary),
    );
    final hasFooter = onSettingsTap != null || avatarWidget != null;
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasFooter)
          Container(
            width: 24,
            height: 1,
            margin: const EdgeInsets.only(bottom: 8),
            color: hairline,
          ),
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
    return Container(
      width: 72,
      decoration: BoxDecoration(
        color: railSurface,
        border: Border(right: BorderSide(color: hairline)),
      ),
      child: LayoutBuilder(
        builder: (_, box) {
          if (box.maxHeight < 300) {
            return SingleChildScrollView(
              primary: false,
              child: Column(children: [brand, navigation, footer]),
            );
          }
          final inset = (onSettingsTap != null && avatarWidget != null)
              ? 122.0
              : 74.0;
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
          padding: EdgeInsets.only(bottom: visible ? 76 : 0),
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
        p.heartbeatEnabled,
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
    final islandGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? [
              Color.alphaBlend(
                cs.primary.withValues(alpha: .06),
                const Color(0xF51C1F27),
              ),
              Color.alphaBlend(
                cs.primary.withValues(alpha: .03),
                const Color(0xF714171E),
              ),
            ]
          : [
              const Color(0xFCFFFFFF),
              Color.alphaBlend(
                cs.primary.withValues(alpha: .025),
                const Color(0xF4F7F9FC),
              ),
            ],
    );
    final islandBorder = (dark ? Colors.white : Colors.black).withValues(
      alpha: dark ? .11 : .075,
    );
    final islandShadows = [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? .38 : .085),
        blurRadius: dark ? 20 : 18,
        offset: const Offset(0, 6),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? .22 : .04),
        blurRadius: 4,
        offset: const Offset(0, 1.5),
      ),
    ];
    Widget island(double width, Widget child) => Container(
      width: width,
      height: 60,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: islandGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: islandShadows,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: islandBorder),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    Widget button(
      String tip,
      IconData icon,
      VoidCallback? tap, {
      VoidCallback? onLongPress,
      bool active = false,
      double size = 22,
      Color? color,
    }) => Tooltip(
      message: tip,
      child: InkWell(
        focusColor: Colors.transparent,
        hoverColor: cs.onSurface.withValues(alpha: dark ? .08 : .05),
        onTap: tap,
        onLongPress: onLongPress,
        onSecondaryTap: onLongPress,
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
    final windowWidth = MediaQuery.sizeOf(context).width;
    final sideMargin = windowWidth >= 1440
        ? 24.0
        : windowWidth >= 840
        ? 16.0
        : 10.0;
    void toggleMute() {
      if (!muted) previousVolume = volume.value;
      volume.apply(player, muted ? previousVolume : 0, persist: true);
    }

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
                  constraints: const BoxConstraints(maxWidth: 1640),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final maxBarWidth = box.maxWidth;
                      final showVolume =
                          windowWidth > 1040 && maxBarWidth >= 764;
                      final showVolumeSlider =
                          showVolume && maxBarWidth >= 1160;
                      final islandGap = maxBarWidth >= 1120 ? 8.0 : 6.0;
                      final shortage = (710 - maxBarWidth).clamp(0.0, 38.0);
                      final wideT = ((maxBarWidth - 1120) / 520).clamp(
                        0.0,
                        1.0,
                      );
                      final buttonWidth = shortage > 0
                          ? 48 - shortage / 5
                          : 48 + wideT * 4;
                      final transportWidth = shortage > 0
                          ? 136 - 2 * shortage / 5
                          : 136 + wideT * 20;
                      final volumeWidth = !showVolume
                          ? 0.0
                          : showVolumeSlider
                          ? 124 + wideT * 36
                          : buttonWidth;
                      final gapCount = showVolume ? 6 : 5;
                      final fixedControls =
                          transportWidth +
                          buttonWidth * 3 +
                          volumeWidth +
                          islandGap * gapCount;
                      final availableFlex = (maxBarWidth - fixedControls).clamp(
                        396.0,
                        1140.0,
                      );
                      final track = (availableFlex * 0.42).clamp(206.0, 460.0);
                      final progress = (availableFlex - track).clamp(
                        190.0,
                        680.0,
                      );
                      final children = [
                        island(
                          track,
                          InkWell(
                            focusColor: Colors.transparent,
                            hoverColor: cs.onSurface.withValues(
                              alpha: dark ? .06 : .04,
                            ),
                            onTap: () => openFullPlayer(context),
                            child: Row(
                              children: [
                                const SizedBox(width: 8),
                                DecoratedBox(
                                  position: DecorationPosition.foreground,
                                  decoration: studioCoverBorder(cs, 13),
                                  child: SmartArtworkImage(
                                    artworkUri: song.artworkUri,
                                    fallbackFilePath: song.localPath,
                                    songId: song.id,
                                    size: 44,
                                    borderRadius: 13,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: MediaQuery.withClampedTextScaling(
                                    maxScaleFactor: 1.32,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          song.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.22,
                                            fontWeight: FontWeight.w800,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          song.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.22,
                                            fontWeight: FontWeight.w500,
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
                                    color: liked
                                        ? Colors.redAccent
                                        : cs.onSurfaceVariant,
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
                          transportWidth,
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
                                child: Tooltip(
                                  message: player.isPlaying ? '暂停' : '播放',
                                  child: InkWell(
                                    focusColor: Colors.transparent,
                                    hoverColor: cs.primary.withValues(
                                      alpha: dark ? .14 : .08,
                                    ),
                                    onTap: player.isPlaying
                                        ? player.pause
                                        : player.resume,
                                    child: Center(
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: cs.primary.withValues(
                                            alpha: dark ? .20 : .12,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          player.isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          size: 28,
                                          color: cs.primary,
                                        ),
                                      ),
                                    ),
                                  ),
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
                            player.heartbeatEnabled ? '心动模式' : '循环模式',
                            player.heartbeatEnabled
                                ? Icons.favorite_rounded
                                : player.loopMode == AppLoopMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            player.heartbeatEnabled
                                ? () => player.setHeartbeat(false)
                                : player.toggleLoopMode,
                            onLongPress: () => showPlayModePickerSheet(
                              context: context,
                              currentMode: player.currentPlayMode,
                              onSelected: player.selectPlayMode,
                            ),
                            active:
                                player.heartbeatEnabled ||
                                player.loopMode != AppLoopMode.off,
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
                            volumeWidth,
                            showVolumeSlider
                                ? Row(
                                    children: [
                                      SizedBox(
                                        width: 44,
                                        child: button(
                                          muted ? '取消静音' : '静音',
                                          muted
                                              ? Icons.volume_off_rounded
                                              : Icons.volume_up_rounded,
                                          volume.interactive
                                              ? toggleMute
                                              : null,
                                          size: 20,
                                        ),
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            right: 14,
                                          ),
                                          child: _VolumeTrack(
                                            volume: volume,
                                            onChanged: (v, {required persist}) {
                                              if (v > .001) previousVolume = v;
                                              volume.apply(
                                                player,
                                                v,
                                                persist: persist,
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : button(
                                    muted ? '取消静音' : '静音',
                                    muted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    volume.interactive ? toggleMute : null,
                                  ),
                          ),
                      ];
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final (i, item) in children.indexed) ...[
                              if (i > 0) SizedBox(width: islandGap),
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

class _VolumeTrack extends StatefulWidget {
  const _VolumeTrack({required this.volume, required this.onChanged});
  final PlayerVolumeState volume;
  final void Function(double value, {required bool persist}) onChanged;

  @override
  State<_VolumeTrack> createState() => _VolumeTrackState();
}

class _VolumeTrackState extends State<_VolumeTrack> {
  double? _dragRatio;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final volume = widget.volume;
    final ratio = (_dragRatio ?? volume.value).clamp(0.0, 1.0);
    return Tooltip(
      message: volume.interactive
          ? '音量 ${(ratio * 100).round()}%'
          : volume.chipLabel,
      child: MouseRegion(
        cursor: volume.interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: LayoutBuilder(
          builder: (_, box) {
            double? ratioAt(Offset local) {
              if (!volume.interactive || box.maxWidth <= 0) return null;
              return (local.dx / box.maxWidth).clamp(0.0, 1.0);
            }

            void dragTo(Offset local) {
              final next = ratioAt(local);
              if (next == null) return;
              setState(() => _dragRatio = next);
              widget.onChanged(next, persist: false);
            }

            void commitDrag() {
              if (!volume.interactive) return;
              final committed = (_dragRatio ?? volume.value).clamp(0.0, 1.0);
              setState(() => _dragRatio = null);
              widget.onChanged(committed, persist: true);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: volume.interactive
                  ? (e) {
                      final next = ratioAt(e.localPosition);
                      if (next == null) return;
                      setState(() => _dragRatio = null);
                      widget.onChanged(next, persist: true);
                    }
                  : null,
              onHorizontalDragStart: volume.interactive
                  ? (e) => dragTo(e.localPosition)
                  : null,
              onHorizontalDragUpdate: volume.interactive
                  ? (e) => dragTo(e.localPosition)
                  : null,
              onHorizontalDragEnd: volume.interactive
                  ? (_) => commitDrag()
                  : null,
              onHorizontalDragCancel: volume.interactive
                  ? () {
                      if (_dragRatio != null) {
                        setState(() => _dragRatio = null);
                      }
                    }
                  : null,
              child: SizedBox(
                height: 28,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 5,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: cs.onSurface.withValues(
                              alpha: dark ? .15 : .11,
                            ),
                          ),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: ratio,
                            child: ColoredBox(
                              color: volume.interactive
                                  ? cs.primary
                                  : cs.onSurface.withValues(alpha: .32),
                            ),
                          ),
                        ],
                      ),
                    ),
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
    final dark = cs.brightness == Brightness.dark;
    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: LayoutBuilder(
          builder: (_, box) {
            void seek(Offset local) {
              if (ms <= 0 || box.maxWidth <= 0) return;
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
                builder: (_, elapsed, _) {
                  final ratio = ms <= 0
                      ? 0.0
                      : (elapsed.inMilliseconds / ms).clamp(0.0, 1.0);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: ratio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                cs.primary.withValues(
                                  alpha: dark ? .24 : .16,
                                ),
                                cs.primary.withValues(
                                  alpha: dark ? .36 : .25,
                                ),
                              ],
                            ),
                            border: ratio > 0.005 && ratio < 0.995
                                ? Border(
                                    right: BorderSide(
                                      color: cs.primary.withValues(
                                        alpha: dark ? .70 : .52,
                                      ),
                                      width: 2,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: FittedBox(
                                child: Text(
                                  time(elapsed),
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Flexible(
                              child: FittedBox(
                                child: Text(
                                  time(total),
                                  style: TextStyle(
                                    color: cs.onSurface.withValues(
                                      alpha: dark ? .76 : .70,
                                    ),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
