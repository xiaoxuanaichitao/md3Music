import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../../widgets/studio_motion/studio_motion.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_dimens.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/ink/long_press_ripple.dart';
import '../crystal_ui/crystal_ui_kit.dart';

enum LaunchPadLayout { feature, tile, pill }

/// LaunchPad 网格卡片：图标 + 名称。
///
/// **按压反馈 = MD3 原生 ink**：卡片主体是 `Material`，内层 `InkWell` 不传
/// `splashFactory`，水波纹由主题决定（Android 非 web → prism 无关的
/// `InkSparkle`，其余平台 → `InkRipple`，见 material_ui `theme_data.dart`
/// 的 `useInkSparkle` 分支）。本项目其它按钮同源取用（如
/// `now_playing_bar.dart` 只在 Windows 显式回退 `InkRipple`），此处不重复平台判断。
///
/// **为什么彻底删掉此前的自绘扭曲波**（2026-11-25）：
/// 旧的按压波往**根 Overlay** 插一层铺满全屏的 `CustomPaint`。`RenderCustomPaint`
/// 在 painter 未覆写 `hitTest` 时，`hitTestSelf` 默认返回 `true`（SDK
/// `rendering/custom_paint.dart`），于是这层装饰性浮层把全屏触摸全部吃掉。
/// 正常路径下松手 280ms 回缩结束会撤层，但点击**已固定**板块走的是切 tab ——
/// `ResponsiveShell` 的 `IndexedStack` 会关掉被切走 tab 的 `TickerMode`，
/// 该 tab 的 ticker 立刻静音，回缩动画永远到不了 `dismissed`，`_removeWave()`
/// 也就永远不执行：浮层永久驻留，新页面"看得见、点不动"，而硬件返回键走
/// `PopScope`、不经命中测试，所以照常可用。改用原生 ink 后不再有任何覆盖层，
/// 该类状态从结构上不存在。
///
/// 交互契约（与父级 `launchpad_page.dart` 的时间轴约定保持不变）：
/// - 单击 → [onTap]（父级：已固定切 tab / 未固定 push 页面）；
/// - 长按识别（系统约 500ms）→ [onLongPressStart]，父级据此起 1500ms 定时器，
///   约 2s 到点执行动作；
/// - 抬手 / 取消 → [onLongPressEnd]，父级撤掉定时器，动作不执行。
///
/// **水波纹就是长按进度条**：卡片用 [LongPressRippleFactory]，波纹从按下起
/// 以 `kLongPressRippleTotal`（2s）的节奏扩散，铺满整卡的那一刻正好是父级
/// 定时器到点、动作落地的那一刻。短按只是波纹快速收尾，不会留下长尾。
/// 波纹由 `Material` 的 ink 宿主绘制，**不是覆盖层**、不吞其它区域的触摸。
///
/// **不把 `onTapCancel` 接到 [onLongPressEnd]**：长按被识别时手势竞技场会把
/// tap 判负、`onTapCancel` 随即触发，若拿它当"松手"，父级的 1500ms 定时器会在
/// 500ms 被立刻取消，长按永远不生效。改用只监听抬手/取消的 `Listener`，
/// 既保留"松手即作废"，又不打断长按。
///
/// 另有一条历史教训（提交 `6ef1d2a1`）：曾因「InkWell 的 TapRecognizer 在竞技场
/// 抢先、长按识别不出来」而移除内层 InkWell。现行的写法是 `InkWell` 同时注册
/// `onTap` 与 `onLongPress`，实测两条路径都正常（见
/// `test/modules/launchpad/launchpad_card_ink_test.dart`）；若日后长按再次失灵，
/// 优先怀疑这里的竞技场共存问题。
class LaunchPadCard extends StatelessWidget {
  final LaunchPadLayout? layout;
  final IconData icon;
  final String label;
  final bool hidden;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;

  const LaunchPadCard({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
    this.hidden = false,
    this.layout,
  });

  /// 设计基准边长：格子按 `格宽 / 84` 求缩放系数（沿用改卡片栅格时的口径，
  /// 改动会让安卓竖屏格子里的图标与标签尺寸整体漂移）。
  static const double _designExtent = 84;

  /// 大色块模式「图标盘 + 与标签间隙」的总高基准（52 + 8），按格内可用
  /// 高度反解缩放系数 s 用：矮格里整体收缩，避免「图标 + 标签」列溢出。
  static const double _blockIconSlotHeight = 52 + AppSpacing.sm;

  /// 大色块模式标签预留：单行约 20dp + 余量。
  static const double _blockLabelReserve = 24;

  Widget _interaction(ShapeBorder? shape, BorderRadius? radius, Widget content) =>
          Listener(
            onPointerDown: (_) => kLaunchPadCardPressed.value = true,
            onPointerUp: (_) {
              kLaunchPadCardPressed.value = false;
              onLongPressEnd();
            },
            onPointerCancel: (_) {
              kLaunchPadCardPressed.value = false;
              onLongPressEnd();
            },
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPressStart,
              onLongPressUp: onLongPressEnd,
              customBorder: shape,
              borderRadius: radius,
              splashFactory: const LongPressRippleFactory(),
              enableFeedback: false,
              child: content,
            ),
          );

  Widget _bento(BuildContext context, LaunchPadLayout layout) {
    final p = StudioGlassPalette.of(context);
    final feature = layout == LaunchPadLayout.feature;
    final pill = layout == LaunchPadLayout.pill;
    final radius = BorderRadius.circular(pill ? 40 : 22);
    final title = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: p.ink, fontWeight: FontWeight.w800,
            fontSize: feature ? 20 : (pill ? 14 : 15)));
    final content = feature
        ? Stack(fit: StackFit.expand, children: [
            Positioned(
              top: -28, right: -18,
              child: Stack(alignment: Alignment.center, children: [
                for (final size in [152.0, 132.0, 112.0, 92.0, 72.0])
                  Container(width: size, height: size, decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.accent.withValues(alpha: .045),
                    border: Border.all(color: p.hairline),
                  )),
                Icon(icon, color: p.accent, size: 36),
              ]),
            ),
            Positioned(
              left: 14, bottom: 14, right: 12,
              child: Row(children: [
                Expanded(child: FittedBox(fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft, child: title)),
                CircleAvatar(radius: 19, backgroundColor: p.accent,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    child: const Icon(Icons.play_arrow_rounded)),
              ]),
            ),
          ])
        : Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: pill ? 11 : 0),
            child: Row(mainAxisSize: pill ? MainAxisSize.min : MainAxisSize.max,
              children: [
                if (pill) ...[
                  Icon(icon, color: p.accent, size: 18),
                  const SizedBox(width: 6),
                  Flexible(child: title),
                ] else ...[
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft, child: title)),
                  const SizedBox(width: 4),
                  CircleAvatar(radius: 17, backgroundColor: p.pillFill,
                      foregroundColor: p.accent, child: Icon(icon, size: 20)),
                ],
              ],
            ),
          );
    if (studioExpressiveSurfaceEnabled(context)) {
      return Material(
        color: feature
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: _interaction(null, radius, content),
      );
    }
    return StudioGlassCard(
      emphasized: feature,
      blur: feature,
      borderRadius: radius,
      child: StudioClickSpark(
        enabled: !feature,
        child: Material(
          type: MaterialType.transparency,
          child: _interaction(null, radius, content),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (layout != null) return _bento(context, layout!);
    final cs = Theme.of(context).colorScheme;

    // 全尺寸自适应：按格子实际宽度等比缩放，上限跟随当前格子高度（1.6），
    // 窄屏一格很窄时收敛到 1.0，避免图标溢出格子压到邻居。
    final tp = context.watch<ThemeProvider>();
    final wallpaper = tp.useBackgroundImage;
    final crystal = tp.crystalUiEnabled;
    // 关自定义壁纸 → 「大色块」样式：整卡 surfaceContainerLow 实色块、
    // 图标 36 基准 + primary 着色；开壁纸 → 透明浮图标（壁纸透出）。
    final blockMode = !wallpaper;

    // 图标倍数按平台：Android 1.25x、Windows 2x，其余 1x（仅壁纸模式生效）。
    final iconFactor = Platform.isAndroid
        ? 1.25
        : (Platform.isWindows ? 2.0 : 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final s = (constraints.maxWidth / _designExtent).clamp(1.0, 1.35);
        // 大色块模式「图标盘 + 间隙 + 标签」要装进格子内：宽度档上限 1.35 的
        // 整套在安卓竖屏正方形格（≈118dp）会超可用高度（盘≈70+间隙+标签≈101
        // > ≈97）→ Column 溢出。按格内可用高度再收一档 s（矮格整体收敛，
        // Windows 大格仍由宽度档 1.35 决定，不变外观）；壁纸浮层不受此约束。
        final double sBlock;
        if (blockMode) {
          final hBudget =
              constraints.maxHeight - _blockLabelReserve - 2 * (AppSpacing.sm * 1.35);
          sBlock = math.min(s, (hBudget / _blockIconSlotHeight).clamp(0.6, 1.35));
        } else {
          sBlock = s;
        }
        // 图标 + 底盘：大色块模式整卡已是实色块，不垫小底盘，图标 36 基准 +
        // primary 着色；壁纸模式透明底盘，图标直接浮在壁纸上。
        final iconWidget = Container(
          width: 52 * sBlock,
          height: 52 * sBlock,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12 * sBlock),
          ),
          child: Center(
            child: Icon(
              icon,
              size: blockMode ? 36 * sBlock : 26 * sBlock * iconFactor,
              color: blockMode
                  ? cs.primary
                  : (hidden ? cs.onSurfaceVariant : cs.onPrimaryContainer),
            ),
          ),
        );

        final bool crystalBlock = crystal && blockMode;
        const crystalShape = BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        );
        final Color gold = crystalGoldColor(context);

        return Material(
          // 绯晶模式：微透雪花石膏/曜石切角卡 + 香槟金细线；经典大色块：实色圆角卡；壁纸：透明。
          color: crystalBlock
              ? crystalCardSurface(context, emphasized: !hidden)
              : (blockMode ? cs.surfaceContainerLow : Colors.transparent),
          surfaceTintColor: Colors.transparent,
          shape: crystalBlock
              ? crystalShape.copyWith(
                  side: BorderSide(
                    color: hidden
                        ? gold.withValues(alpha: 0.34)
                        : cs.primary.withValues(alpha: 0.42),
                    width: hidden ? 0.8 : 0.9,
                  ),
                )
              : null,
          borderRadius: crystalBlock ? null : AppRadius.lgAll,
          clipBehavior: Clip.antiAlias,
          child: _interaction(
            crystalBlock ? crystalShape : null,
            crystalBlock ? null : AppRadius.lgAll,
            Stack(
                children: [
                  if (crystalBlock && !hidden)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: CrystalDiamond(
                        size: 5,
                        color: cs.primary.withValues(alpha: 0.72),
                      ),
                    ),
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.sm * sBlock),
                      child: blockMode
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                iconWidget,
                                Gap(AppSpacing.sm * sBlock),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                  ),
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: crystal
                                              ? FontWeight.w500
                                              : FontWeight.w600,
                                          letterSpacing: crystal ? 0.6 : null,
                                          color: hidden
                                              ? cs.onSurfaceVariant
                                              : cs.onSurface,
                                        ),
                                  ),
                                ),
                              ],
                            )
                          : Stack(
                              alignment: Alignment.center,
                              children: [
                                iconWidget,
                                // 标签沉底：图标不为其让位，格心即图标心。
                                Positioned(
                                  left: AppSpacing.xs,
                                  right: AppSpacing.xs,
                                  bottom: 0,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: crystal
                                              ? FontWeight.w500
                                              : FontWeight.w600,
                                          letterSpacing: crystal ? 0.6 : null,
                                          color: hidden
                                              ? cs.onSurfaceVariant
                                              : cs.onSurface,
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
        ); // Material
      },
    ); // LayoutBuilder
  }
}
