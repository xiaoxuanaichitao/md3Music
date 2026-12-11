import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:md3music/core/layout/bottom_chrome_sink.dart';
import 'package:md3music/core/services/windows_fullscreen.dart';
import 'package:md3music/core/widgets/windows_caption_buttons.dart';

/// 仅 Windows：窗口外壳（自绘标题栏 + 真全屏顶部悬停唤出条）。
///
/// 当新版桌面外壳（`DesktopShell`）挂载其一体化顶部工具栏时，会置位
/// [integratedTitleBarActive]，本组件随之隐藏自身的 32dp 标题栏，避免双层顶栏。
/// 当进入真全屏（F11 / 全屏按钮）时，隐藏常驻标题栏实现 100% 边缘到边缘全屏，
/// 鼠标移至屏幕最顶部时自动平滑浮现顶部退出全屏控制条。
class WindowsWindowFrame extends StatefulWidget {
  const WindowsWindowFrame({super.key, required this.child});

  /// 新版桌面外壳一体化顶栏是否接管窗口控制栏（避免与本组件 32dp 顶栏叠加）。
  static final ValueNotifier<bool> integratedTitleBarActive =
      ValueNotifier<bool>(false);

  final Widget child;

  @override
  State<WindowsWindowFrame> createState() => _WindowsWindowFrameState();
}

class _WindowsWindowFrameState extends State<WindowsWindowFrame> {
  static const _channel = MethodChannel('md3music/window_tray');

  bool _fullscreenHoverRevealed = false;
  Timer? _hideRevealTimer;

  @override
  void dispose() {
    _hideRevealTimer?.cancel();
    super.dispose();
  }

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Widget 测试没有原生 runner；实际运行须使用同一构建中的 Dart 与 runner。
    } on PlatformException catch (error) {
      debugPrint('Windows window control $method failed: $error');
    }
  }

  void _showFullscreenRevealBar() {
    _hideRevealTimer?.cancel();
    if (!_fullscreenHoverRevealed) {
      setState(() => _fullscreenHoverRevealed = true);
    }
  }

  void _scheduleHideFullscreenRevealBar() {
    _hideRevealTimer?.cancel();
    _hideRevealTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted && _fullscreenHoverRevealed) {
        setState(() => _fullscreenHoverRevealed = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows) return widget.child;
    final colors = Theme.of(context).colorScheme;
    // 本组件位于 MaterialApp.builder，Navigator 的 Overlay 是后代而非祖先。
    // 三键的 Tooltip 悬停需要独立宿主，否则 release 会被错误占位替换成白块。
    return Overlay.wrap(
      child: ValueListenableBuilder<double>(
        valueListenable: PlayerPanelSignal.expansion,
        builder: (context, expansion, child) => ValueListenableBuilder<bool>(
          valueListenable: WindowsWindowFrame.integratedTitleBarActive,
          builder: (context, integrated, _) => ValueListenableBuilder<bool>(
            valueListenable: WindowsFullscreen.active,
            builder: (context, fullscreen, _) {
              final bool showFallbackBar =
                  expansion <= 0 && !integrated && !fullscreen;
              final bool showFullscreenTopSensor =
                  expansion <= 0 && fullscreen;
              return Stack(
                children: [
                  Column(
                    children: [
                      Visibility(
                        visible: showFallbackBar,
                        child: SizedBox(
                          height: 32,
                          child: ColoredBox(
                            key: const ValueKey('windows_title_bar'),
                            color: colors.surface.withValues(alpha: 0.2),
                            child: Material(
                              type: MaterialType.transparency,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      key: const ValueKey('windows_title_drag'),
                                      behavior: HitTestBehavior.opaque,
                                      onPanStart: (_) => _invoke('startDrag'),
                                      onDoubleTap: () =>
                                          _invoke('toggleMaximize'),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Image.asset(
                                              'assets/images/app_icon.webp',
                                              width: 16,
                                              height: 16,
                                              cacheWidth: 64,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '桃音TaoTone',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  color: colors.onSurface,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  _FullscreenToggleCaptionButton(
                                    fullscreen: fullscreen,
                                    height: 32,
                                    foreground: colors.onSurface,
                                  ),
                                  const WindowsCaptionButtonRow(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: child!),
                    ],
                  ),
                  // 真全屏（主页态）边缘感应条：平时 0 视觉占位，鼠标移到屏幕最顶端平滑唤出控制栏。
                  if (showFullscreenTopSensor) ...[
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 6,
                      child: MouseRegion(
                        opaque: false,
                        onEnter: (_) => _showFullscreenRevealBar(),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      top: _fullscreenHoverRevealed ? 0 : -44,
                      left: 0,
                      right: 0,
                      height: 36,
                      child: MouseRegion(
                        onEnter: (_) => _showFullscreenRevealBar(),
                        onExit: (_) => _scheduleHideFullscreenRevealBar(),
                        child: Material(
                          color: colors.surfaceContainer.withValues(
                            alpha: 0.92,
                          ),
                          elevation: 4,
                          child: Row(
                            children: [
                              const SizedBox(width: 12),
                              Image.asset(
                                'assets/images/app_icon.webp',
                                width: 16,
                                height: 16,
                                cacheWidth: 64,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '桃音TaoTone · 全屏模式（按 F11 或 Esc 退出）',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () {
                                  _fullscreenHoverRevealed = false;
                                  unawaited(WindowsFullscreen.setActive(false));
                                },
                                icon: const Icon(
                                  Icons.fullscreen_exit,
                                  size: 16,
                                ),
                                label: const Text(
                                  '退出全屏',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const WindowsCaptionButtonRow(
                                keyPrefix: 'fullscreen_overlay',
                                height: 36,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

class _FullscreenToggleCaptionButton extends StatefulWidget {
  const _FullscreenToggleCaptionButton({
    required this.fullscreen,
    required this.height,
    required this.foreground,
  });

  final bool fullscreen;
  final double height;
  final Color foreground;

  @override
  State<_FullscreenToggleCaptionButton> createState() =>
      _FullscreenToggleCaptionButtonState();
}

class _FullscreenToggleCaptionButtonState
    extends State<_FullscreenToggleCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.fullscreen ? '退出全屏 (F11)' : '全屏 (F11)';
    return Tooltip(
      message: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(WindowsFullscreen.toggle()),
          child: SizedBox(
            width: 40,
            height: widget.height,
            child: ColoredBox(
              color: _hovered
                  ? widget.foreground.withValues(alpha: 0.1)
                  : Colors.transparent,
              child: Center(
                child: Icon(
                  widget.fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  size: 16,
                  color: widget.foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
