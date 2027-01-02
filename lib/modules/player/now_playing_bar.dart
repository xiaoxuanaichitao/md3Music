import 'dart:async';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/build_flags.dart';
import '../../core/layout/bottom_chrome_dimens.dart';
import '../../core/platform_capabilities.dart' show isWindowsDesktop;
import '../../core/remote/remote_slider.dart';
import '../../core/services/desktop_lyric_service.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/crystal_ui_theme.dart';
import '../../core/theme/motion_constants.dart';
import '../../core/utils/app_haptics.dart';
import '../../data/models/song.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/player_playlist_view.dart';
import '../../widgets/smart_artwork_image.dart';
import 'full_player_route.dart';
import 'play_mode_picker_sheet.dart';
import 'playback_center_sheet.dart';
import 'player_volume_state.dart';

/// 现代桌面端全宽底部播放栏（天乐电脑版）。
///
/// 布局：
/// - 左：50dp 封面（悬停浮现展开图标，点击进完整播放页）+ 歌名/歌手 + 音质徽章 + 红心收藏；
/// - 中：播放模式 / 上一首 / 主播放暂停 / 下一首 / 桌面歌词开关（「词」）+ 拖动预览不卡顿的进度条；
/// - 右：静音键 + 常驻音量滑块（支持滚轮微调）+ 侧滑播放队列抽屉 + 展开播放页按钮。
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key});

  /// 桌面端底栏高度（比旧版 72 略舒展 4dp，兼容三行内容不拥挤）。
  static const double _kBarHeight = 76.0;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    final cs = Theme.of(context).colorScheme;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    // Windows 桌面端保持常驻底栏（无歌时显示柔和空态，避免起播时整窗高度跳动）；
    // 非 Windows（如平板桌面外壳）维持原有无歌收起行为。
    final bool showBar = song != null || isWindowsDesktop;

    return ValueListenableBuilder<double>(
      valueListenable: playerExpansion,
      builder: (context, exp, child) {
        final opacity = (1.0 - exp).clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: exp > 0.5,
          child: Opacity(opacity: opacity, child: child),
        );
      },
      child: AnimatedSize(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: M3ExpressiveMotion.barVisibilityCurve,
        alignment: Alignment.bottomCenter,
        child: !showBar
            ? const SizedBox(width: double.infinity)
            : _buildBar(context, player, song, cs),
      ),
    );
  }

  Widget _buildBar(
    BuildContext context,
    PlayerProvider player,
    Song? song,
    ColorScheme cs,
  ) {
    final theme = context.watch<ThemeProvider?>();
    final crystalUi = theme?.crystalUiEnabled ?? false;
    final wallpaperOn = theme?.useBackgroundImage ?? false;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final dividerColor = crystalUi
        ? (isLight ? CrystalPalette.lightGold : CrystalPalette.darkGold)
              .withValues(alpha: 0.48)
        : cs.outlineVariant.withValues(alpha: 0.45);
    final barHeight = isWindowsDesktop
        ? _kBarHeight
        : BottomChromeDimens.nowPlayingBarHeight;

    return Material(
      color: wallpaperOn
          ? cs.surfaceContainer.withValues(alpha: 0.72)
          : crystalUi
              ? cs.surfaceContainerLowest.withValues(alpha: 0.94)
              : cs.surfaceContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(
            height: 1,
            thickness: crystalUi ? 0.85 : 1,
            color: dividerColor,
          ),
          SizedBox(
            height: barHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  // 左：封面 + 歌名/歌手 + 音质徽章 + 收藏
                  Expanded(
                    flex: 3,
                    child: song == null
                        ? _NowPlayingIdleInfo(cs: cs)
                        : _NowPlayingInfo(player: player, song: song),
                  ),
                  const SizedBox(width: 8),
                  // 中：播控按钮组 + 丝滑进度条（独立重绘边界）
                  Expanded(
                    flex: 4,
                    child: RepaintBoundary(
                      child: _NowPlayingControls(player: player, hasSong: song != null),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 右：音量条 + 播放队列抽屉 + 全屏展开
                  Expanded(
                    flex: 3,
                    child: _NowPlayingTools(player: player, hasSong: song != null),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingIdleInfo extends StatelessWidget {
  const _NowPlayingIdleInfo({required this.cs});
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
            borderRadius: AppRadius.coverAll,
          ),
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'assets/images/app_icon.webp',
                width: 24,
                height: 24,
                cacheWidth: 64,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '桃音',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '选择一首歌曲开始聆听',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NowPlayingInfo extends StatefulWidget {
  const _NowPlayingInfo({required this.player, required this.song});

  final PlayerProvider player;
  final Song song;

  @override
  State<_NowPlayingInfo> createState() => _NowPlayingInfoState();
}

class _NowPlayingInfoState extends State<_NowPlayingInfo> {
  bool _coverHovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final favorites = context.watch<FavoritesProvider?>();
    final isFav = favorites?.isFavorite(widget.song.id) ?? false;
    final qualityLabel = widget.player.currentQualityLabel;
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    return Row(
      children: [
        // 封面：悬停浮现「展开播放页」暗遮罩，点击进入完整播放页
        Tooltip(
          message: '展开完整播放页 (F)',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _coverHovered = true),
            onExit: (_) => setState(() => _coverHovered = false),
            child: GestureDetector(
              onTap: () {
                AppHaptics.click(HapticCategory.navigation);
                openFullPlayer(context);
              },
              child: ClipRRect(
                borderRadius: AppRadius.coverAll,
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SmartArtworkImage(
                        artworkUri: widget.song.artworkUri,
                        fallbackFilePath: widget.song.localPath,
                        songId: widget.song.id,
                        size: 50,
                        borderRadius: AppRadius.cover,
                      ),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 140),
                        opacity: _coverHovered ? 1.0 : 0.0,
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.45),
                          child: const Center(
                            child: Icon(
                              Icons.open_in_full_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // 歌名 + 音质徽章 + 歌手
        Expanded(
          child: InkWell(
            borderRadius: AppRadius.smAll,
            onTap: () {
              AppHaptics.click(HapticCategory.navigation);
              openFullPlayer(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.song.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isWide && qualityLabel.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        MouseRegion(
                          cursor: widget.song.isOnline
                              ? SystemMouseCursors.click
                              : SystemMouseCursors.basic,
                          child: GestureDetector(
                            onTap: widget.song.isOnline
                                ? () => showPlaybackCenterSheet(context)
                                : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                qualityLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (favorites != null)
          IconButton(
            iconSize: 19,
            visualDensity: VisualDensity.compact,
            tooltip: isFav ? '取消收藏' : '喜欢这首歌',
            icon: Icon(
              isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: isFav ? cs.primary : cs.onSurfaceVariant,
            ),
            onPressed: () {
              AppHaptics.click(HapticCategory.transport);
              favorites.toggleFavorite(widget.song);
            },
          ),
      ],
    );
  }
}

class _NowPlayingControls extends StatefulWidget {
  const _NowPlayingControls({
    required this.player,
    required this.hasSong,
  });

  final PlayerProvider player;
  final bool hasSong;

  @override
  State<_NowPlayingControls> createState() => _NowPlayingControlsState();
}

class _NowPlayingControlsState extends State<_NowPlayingControls> {
  /// 拖动进度条期间的本地预览毫秒值：松手后一次性 seek，避免高频拖动引发卡顿/回弹。
  double? _draggingMs;
  bool _seekHovered = false;
  bool _lyricEnabled = DesktopLyricService.instance.enabled;

  @override
  void initState() {
    super.initState();
    DesktopLyricService.instance.addListener(_onDesktopLyricChanged);
  }

  @override
  void dispose() {
    DesktopLyricService.instance.removeListener(_onDesktopLyricChanged);
    super.dispose();
  }

  void _onDesktopLyricChanged() {
    final next = DesktopLyricService.instance.enabled;
    if (mounted && _lyricEnabled != next) {
      setState(() => _lyricEnabled = next);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  IconData _loopIcon(PlayerProvider player) {
    if (player.heartbeatEnabled) return Icons.favorite_rounded;
    if (player.shuffleEnabled) return Icons.shuffle_rounded;
    switch (player.loopMode) {
      case AppLoopMode.one:
        return Icons.repeat_one_rounded;
      case AppLoopMode.all:
        return Icons.repeat_on_rounded;
      case AppLoopMode.off:
        return Icons.repeat_rounded;
    }
  }

  String _loopTooltip(PlayerProvider player) {
    if (player.heartbeatEnabled) return '心动模式（点击切换，长按直选）';
    if (player.shuffleEnabled) return '随机播放（点击切换，长按直选）';
    switch (player.loopMode) {
      case AppLoopMode.one:
        return '单曲循环（点击切换，长按直选）';
      case AppLoopMode.all:
        return '列表循环（点击切换，长按直选）';
      case AppLoopMode.off:
        return '顺序播放（点击切换，长按直选）';
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final cs = Theme.of(context).colorScheme;
    final modeActive =
        player.heartbeatEnabled ||
        player.shuffleEnabled ||
        player.loopMode != AppLoopMode.off;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 第一行：播放模式 + 上一首 + 主播放/暂停 + 下一首 + 桌面歌词（「词」）
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onLongPress: widget.hasSong
                  ? () => showPlayModePickerSheet(
                      context: context,
                      currentMode: player.currentPlayMode,
                      onSelected: player.selectPlayMode,
                    )
                  : null,
              onSecondaryTap: widget.hasSong
                  ? () => showPlayModePickerSheet(
                      context: context,
                      currentMode: player.currentPlayMode,
                      onSelected: player.selectPlayMode,
                    )
                  : null,
              child: IconButton(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: _loopTooltip(player),
                icon: Icon(
                  _loopIcon(player),
                  color: modeActive ? cs.primary : cs.onSurfaceVariant,
                ),
                onPressed: widget.hasSong
                    ? () {
                        AppHaptics.click(HapticCategory.transport);
                        player.cyclePlayMode();
                      }
                    : null,
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              iconSize: 22,
              visualDensity: VisualDensity.compact,
              tooltip: '上一首 (Ctrl+←)',
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: widget.hasSong
                  ? () {
                      AppHaptics.click(HapticCategory.transport);
                      player.previous();
                    }
                  : null,
            ),
            const SizedBox(width: 6),
            M3EFilledButton(
              tooltip: player.isPlaying ? '暂停 (Space)' : '播放 (Space)',
              shape: M3EButtonShape.round,
              splashFactory: isWindowsDesktop ? InkRipple.splashFactory : null,
              decoration: const M3EButtonDecoration(
                fixedSize: Size(38, 38),
                padding: EdgeInsets.zero,
              ),
              onPressed: widget.hasSong
                  ? () {
                      AppHaptics.click(HapticCategory.transport);
                      if (player.isPlaying) {
                        player.pause();
                      } else {
                        player.resume();
                      }
                    }
                  : null,
              child: Icon(
                player.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 22,
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              iconSize: 22,
              visualDensity: VisualDensity.compact,
              tooltip: '下一首 (Ctrl+→)',
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: widget.hasSong
                  ? () {
                      AppHaptics.click(HapticCategory.transport);
                      player.next();
                    }
                  : null,
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: _lyricEnabled ? '关闭桌面歌词' : '开启桌面歌词',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  AppHaptics.click(HapticCategory.transport);
                  unawaited(DesktopLyricService.instance.toggle());
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _lyricEnabled
                        ? cs.primaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      '词',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _lyricEnabled
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _lyricEnabled
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        // 第二行：高精度进度条（拖动本地预览，松手一次性 seek）
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ValueListenableBuilder<Duration>(
            valueListenable: player.positionNotifier,
            builder: (context, pos, _) {
              final dur = player.duration ?? Duration.zero;
              final maxMs = dur.inMilliseconds.toDouble();
              final currentMs = maxMs > 0
                  ? (_draggingMs ?? pos.inMilliseconds.toDouble())
                        .clamp(0.0, maxMs)
                  : 0.0;
              final displayPos = Duration(milliseconds: currentMs.round());
              const timeStyle = TextStyle(
                fontSize: 11,
                fontFeatures: [FontFeature.tabularFigures()],
              );

              return Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      widget.hasSong ? _fmt(displayPos) : '--:--',
                      textAlign: TextAlign.end,
                      style: timeStyle.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _seekHovered = true),
                      onExit: (_) => setState(() => _seekHovered = false),
                      child: SizedBox(
                        height: 20,
                        child: kTvBuild
                            ? RemoteSlider(
                                value: maxMs > 0 ? currentMs : 0.0,
                                max: maxMs > 0 ? maxMs : 1.0,
                                onChanged: maxMs > 0
                                    ? (v) => player.seek(
                                          Duration(milliseconds: v.round()),
                                          forceNotify: true,
                                        )
                                    : null,
                              )
                            : SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: _seekHovered || _draggingMs != null
                                      ? 4.0
                                      : 3.0,
                                  thumbShape: RoundSliderThumbShape(
                                    enabledThumbRadius:
                                        _seekHovered || _draggingMs != null
                                            ? 6.0
                                            : 4.5,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 11,
                                  ),
                                  inactiveTrackColor: cs.onSurface.withValues(
                                    alpha: 0.14,
                                  ),
                                ),
                                child: Slider(
                                  value: maxMs > 0 ? currentMs : 0.0,
                                  max: maxMs > 0 ? maxMs : 1.0,
                                  onChangeStart: maxMs > 0
                                      ? (v) => setState(() => _draggingMs = v)
                                      : null,
                                  onChanged: maxMs > 0
                                      ? (v) => setState(() => _draggingMs = v)
                                      : null,
                                  onChangeEnd: maxMs > 0
                                      ? (v) {
                                          setState(() => _draggingMs = null);
                                          player.seek(
                                            Duration(milliseconds: v.round()),
                                            forceNotify: true,
                                          );
                                        }
                                      : null,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 42,
                    child: Text(
                      widget.hasSong ? _fmt(dur) : '--:--',
                      style: timeStyle.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 底部栏右侧桌面工具组：静音/常驻音量条（支持鼠标滚轮）+ 播放队列抽屉 + 展开播放页。
class _NowPlayingTools extends StatefulWidget {
  const _NowPlayingTools({
    required this.player,
    required this.hasSong,
  });

  final PlayerProvider player;
  final bool hasSong;

  @override
  State<_NowPlayingTools> createState() => _NowPlayingToolsState();
}

class _NowPlayingToolsState extends State<_NowPlayingTools> {
  double _volumeBeforeMute = 0.7;
  double? _draggingVolume;

  IconData _volumeIcon(double value) {
    if (value <= 0.001) return Icons.volume_off_rounded;
    if (value < 0.5) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  void _toggleMute(PlayerVolumeState volState) {
    if (!volState.interactive) return;
    if (volState.value > 0.001) {
      _volumeBeforeMute = volState.value;
      unawaited(volState.apply(widget.player, 0.0, persist: true));
    } else {
      final restored = _volumeBeforeMute > 0.05 ? _volumeBeforeMute : 0.7;
      unawaited(volState.apply(widget.player, restored, persist: true));
    }
  }

  void _handleVolumeScroll(PointerScrollEvent event, PlayerVolumeState volState) {
    if (!volState.interactive) return;
    final delta = event.scrollDelta.dy < 0 ? 0.05 : -0.05;
    final next = (volState.value + delta).clamp(0.0, 1.0);
    unawaited(volState.apply(widget.player, next, persist: true));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final showInlineVolumeSlider = width >= 920;
    final volState = PlayerVolumeState.of(widget.player);
    final displayVol = (_draggingVolume ?? volState.value).clamp(0.0, 1.0);
    final queueCount = widget.player.playlist.length;

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // 音量区：支持点击静音、滑块拖拽、鼠标滚轮微调
        Listener(
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent) {
              _handleVolumeScroll(signal, volState);
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 19,
                visualDensity: VisualDensity.compact,
                tooltip: volState.interactive
                    ? (displayVol <= 0.001
                          ? '取消静音 (Ctrl+M)'
                          : '静音 · 音量 ${(displayVol * 100).round()}% (滚轮可调)')
                    : PlayerVolumeState.unityChipLabel,
                icon: Icon(
                  _volumeIcon(displayVol),
                  color: displayVol <= 0.001
                      ? cs.error
                      : cs.onSurfaceVariant,
                ),
                onPressed: volState.interactive
                    ? () => _toggleMute(volState)
                    : null,
              ),
              if (showInlineVolumeSlider)
                SizedBox(
                  width: 96,
                  height: 24,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                      inactiveTrackColor: cs.onSurface.withValues(alpha: 0.14),
                    ),
                    child: Slider(
                      value: displayVol,
                      min: 0.0,
                      max: 1.0,
                      onChanged: volState.interactive
                          ? (v) {
                              setState(() => _draggingVolume = v);
                              unawaited(
                                volState.apply(
                                  widget.player,
                                  v,
                                  persist: false,
                                ),
                              );
                            }
                          : null,
                      onChangeEnd: volState.interactive
                          ? (v) {
                              setState(() => _draggingVolume = null);
                              unawaited(
                                volState.apply(
                                  widget.player,
                                  v,
                                  persist: true,
                                ),
                              );
                            }
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        // 播放队列侧滑抽屉入口（带歌曲数提示）
        Tooltip(
          message: '当前播放队列 ($queueCount 首)',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              AppHaptics.click(HapticCategory.navigation);
              openDesktopQueueDrawer(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.queue_music_rounded,
                    size: 20,
                    color: cs.onSurfaceVariant,
                  ),
                  if (queueCount > 0) ...[
                    const SizedBox(width: 3),
                    Text(
                      queueCount > 999 ? '999+' : '$queueCount',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        // 展开完整播放页按钮
        IconButton(
          iconSize: 18,
          visualDensity: VisualDensity.compact,
          tooltip: '完整播放页 (F)',
          icon: Icon(
            Icons.open_in_full_rounded,
            color: widget.hasSong
                ? cs.onSurfaceVariant
                : cs.onSurfaceVariant.withValues(alpha: 0.35),
          ),
          onPressed: widget.hasSong
              ? () {
                  AppHaptics.click(HapticCategory.navigation);
                  openFullPlayer(context);
                }
              : null,
        ),
      ],
    );
  }
}

/// 桌面右侧滑出式「当前播放队列」抽屉内容，直接复用 [PlayerPlaylistView]。
class _DesktopQueueDrawerContent extends StatefulWidget {
  const _DesktopQueueDrawerContent();

  @override
  State<_DesktopQueueDrawerContent> createState() =>
      _DesktopQueueDrawerContentState();
}

class _DesktopQueueDrawerContentState
    extends State<_DesktopQueueDrawerContent> {
  final PlaylistScrollAnchor _scrollAnchor = PlaylistScrollAnchor();

  @override
  void dispose() {
    _scrollAnchor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final count = context.select<PlayerProvider, int>((p) => p.playlist.length);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Icon(Icons.queue_music_rounded, size: 20, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '当前播放队列 ($count)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: '关闭',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: cs.outlineVariant.withValues(alpha: 0.4),
        ),
        Expanded(
          child: PlayerPlaylistView(
            scrollAnchor: _scrollAnchor,
            useAmColors: false,
          ),
        ),
      ],
    );
  }
}

void openDesktopQueueDrawer(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭播放列表',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, __) {
      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 52, 10, 82),
          child: Material(
            color: cs.surfaceContainerHigh,
            elevation: 12,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 390,
              child: const _DesktopQueueDrawerContent(),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}
