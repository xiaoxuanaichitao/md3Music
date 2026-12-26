import 'dart:ui';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../core/build_flags.dart';
import '../core/remote/remote_slider.dart';
import 'yesplay_lyric_preferences.dart';

/// YesPlay 剧场播放页的歌词显示调节面板。
///
/// 监听 [YesPlayLyricPreferences.instance] 实时刷新，可在设置页和 YesPlay
/// 播放页轻量浮层中共用；修改字号、行间距、字重、对齐与副行开关时即时生效。
class YesPlayLyricPreferencesPanel extends StatelessWidget {
  const YesPlayLyricPreferencesPanel({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final prefs = YesPlayLyricPreferences.instance;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final gap = compact ? 8.0 : 12.0;
    final padding = compact
        ? const EdgeInsets.fromLTRB(16, 8, 16, 16)
        : const EdgeInsets.fromLTRB(20, 16, 20, 20);
    final valueStyle = theme.textTheme.labelLarge?.copyWith(
      color: colorScheme.primary,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w500,
    );

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        final lineSpacingDivisions =
            ((YesPlayLyricPreferences.maxLineSpacing -
                        YesPlayLyricPreferences.minLineSpacing) *
                    20)
                .round();
        final weightDivisions = (YesPlayLyricPreferences.maxFontWeight -
                YesPlayLyricPreferences.minFontWeight) ~/
            100;

        return Padding(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题栏 + 重置按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '歌词显示（YesPlay）',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => prefs.reset(),
                    child: const Text('重置'),
                  ),
                ],
              ),
              SizedBox(height: gap * 0.5),

              // 字号滑块
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('字号', style: labelStyle)),
                  const SizedBox(width: 8),
                  Text('${prefs.fontSize.round()} px', style: valueStyle),
                ],
              ),
              kTvBuild
                  ? RemoteSlider(
                      min: YesPlayLyricPreferences
                          .minFontSizeForCurrentPlatform,
                      max: YesPlayLyricPreferences
                          .maxFontSizeForCurrentPlatform,
                      value: prefs.fontSize,
                      onChanged: prefs.setFontSize,
                    )
                  : M3ESlider(
                      min: YesPlayLyricPreferences
                          .minFontSizeForCurrentPlatform,
                      max: YesPlayLyricPreferences
                          .maxFontSizeForCurrentPlatform,
                      value: prefs.fontSize,
                      onChanged: prefs.setFontSize,
                    ),
              SizedBox(height: gap * 0.5),

              // 行间距滑块
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('行间距', style: labelStyle)),
                  const SizedBox(width: 8),
                  Text(
                    '${prefs.lineSpacing.toStringAsFixed(2)} ×',
                    style: valueStyle,
                  ),
                ],
              ),
              kTvBuild
                  ? RemoteSlider(
                      min: YesPlayLyricPreferences.minLineSpacing,
                      max: YesPlayLyricPreferences.maxLineSpacing,
                      divisions: lineSpacingDivisions,
                      value: prefs.lineSpacing,
                      onChanged: prefs.setLineSpacing,
                    )
                  : M3ESlider(
                      min: YesPlayLyricPreferences.minLineSpacing,
                      max: YesPlayLyricPreferences.maxLineSpacing,
                      divisions: lineSpacingDivisions,
                      value: prefs.lineSpacing,
                      onChanged: prefs.setLineSpacing,
                    ),
              SizedBox(height: gap * 0.5),

              // 字重滑块
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('字重', style: labelStyle)),
                  const SizedBox(width: 8),
                  Text(
                    _fontWeightLabel(prefs.fontWeightValue),
                    style: valueStyle,
                  ),
                ],
              ),
              kTvBuild
                  ? RemoteSlider(
                      min: YesPlayLyricPreferences.minFontWeight.toDouble(),
                      max: YesPlayLyricPreferences.maxFontWeight.toDouble(),
                      divisions: weightDivisions,
                      value: prefs.fontWeightValue.toDouble(),
                      onChanged: (v) => prefs.setFontWeight(v.round()),
                    )
                  : M3ESlider(
                      min: YesPlayLyricPreferences.minFontWeight.toDouble(),
                      max: YesPlayLyricPreferences.maxFontWeight.toDouble(),
                      divisions: weightDivisions,
                      value: prefs.fontWeightValue.toDouble(),
                      onChanged: (v) => prefs.setFontWeight(v.round()),
                    ),
              SizedBox(height: gap),

              // 歌词对齐选择
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text('歌词对齐', style: labelStyle),
                  M3EToggleButtonGroup(
                    actions: const [
                      M3EToggleButtonGroupAction(
                        icon: Icon(Icons.format_align_left_rounded),
                        label: Text('置左'),
                      ),
                      M3EToggleButtonGroupAction(
                        icon: Icon(Icons.format_align_center_rounded),
                        label: Text('居中'),
                      ),
                    ],
                    size: M3EButtonSize.xs,
                    density: M3EButtonGroupDensity.compact,
                    style: M3EButtonStyle.outlined,
                    selectedIndex:
                        prefs.alignment == YesPlayLyricAlignment.left ? 0 : 1,
                    onSelectedIndexChanged: (index) {
                      if (index == null) return;
                      prefs.setAlignment(
                        index == 0
                            ? YesPlayLyricAlignment.left
                            : YesPlayLyricAlignment.center,
                      );
                    },
                  ),
                ],
              ),
              SizedBox(height: gap),

              // 显示翻译/罗马音开关
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('显示翻译/罗马音', style: labelStyle)),
                  const SizedBox(width: 8),
                  Switch(
                    value: prefs.showAuxiliary,
                    onChanged: prefs.setShowAuxiliary,
                  ),
                ],
              ),
              SizedBox(height: gap * 0.75),

              // 副行内容切换（翻译 / 罗马音，关闭开关时禁用并弱化）
              IgnorePointer(
                ignoring: !prefs.showAuxiliary,
                child: AnimatedOpacity(
                  opacity: prefs.showAuxiliary ? 1.0 : 0.42,
                  duration: const Duration(milliseconds: 160),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text('副行内容', style: labelStyle),
                      M3EToggleButtonGroup(
                        actions: const [
                          M3EToggleButtonGroupAction(label: Text('翻译')),
                          M3EToggleButtonGroupAction(label: Text('罗马音')),
                        ],
                        size: M3EButtonSize.xs,
                        density: M3EButtonGroupDensity.compact,
                        style: M3EButtonStyle.outlined,
                        selectedIndex: prefs.displayMode ==
                                YesPlayLyricDisplayMode.translation
                            ? 0
                            : 1,
                        onSelectedIndexChanged: prefs.showAuxiliary
                            ? (index) {
                                if (index == null) return;
                                prefs.setDisplayMode(
                                  index == 0
                                      ? YesPlayLyricDisplayMode.translation
                                      : YesPlayLyricDisplayMode.roma,
                                );
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 字重数值 → 中文标签（400~900）。
  String _fontWeightLabel(int value) {
    switch (value) {
      case 400:
        return '常规';
      case 500:
        return '中等';
      case 600:
        return '半粗';
      case 700:
        return '粗体';
      case 800:
        return '特粗';
      case 900:
        return '黑体';
      default:
        return '$value';
    }
  }
}

/// 弹出 YesPlay 歌词显示调节面板。
///
/// 采用柔和透明蒙层（`barrierColor: Colors.black.withValues(alpha: 0.25)`）
/// 与半透明磨砂卡片：宽屏限制最大宽度并靠右下展示，窄屏贴底弹出，方便用户在
/// 播放页拖动滑块时直接观察背后歌词实时变化。
Future<void> showYesPlayLyricPreferencesSheet(
  BuildContext context, {
  bool darkSurface = false,
}) {
  final callerTheme = Theme.of(context);
  final family = callerTheme.textTheme.bodyMedium?.fontFamily;
  final fallback = callerTheme.textTheme.bodyMedium?.fontFamilyFallback;
  final ThemeData effectiveTheme;
  if (darkSurface) {
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: callerTheme.colorScheme.primary,
        brightness: Brightness.dark,
      ),
    );
    effectiveTheme = base.copyWith(
      textTheme: family == null
          ? base.textTheme
          : base.textTheme.apply(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
    );
  } else {
    effectiveTheme = callerTheme;
  }

  final barrierLabel =
      MaterialLocalizations.of(context).modalBarrierDismissLabel;

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.25),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.sizeOf(dialogContext);
      final isWide = size.width >= 720;
      final isDark = darkSurface || effectiveTheme.brightness == Brightness.dark;
      final surfaceColor = darkSurface
          ? const Color(0xD916181F)
          : (isDark
              ? effectiveTheme.colorScheme.surfaceContainerHigh
                  .withValues(alpha: 0.90)
              : effectiveTheme.colorScheme.surface.withValues(alpha: 0.92));
      final borderColor = darkSurface
          ? Colors.white.withValues(alpha: 0.14)
          : effectiveTheme.colorScheme.outlineVariant.withValues(alpha: 0.45);
      final borderRadius = isWide
          ? BorderRadius.circular(24)
          : const BorderRadius.vertical(top: Radius.circular(24));

      Widget sheetBody = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: borderRadius,
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SafeArea(
                top: false,
                left: !isWide,
                right: !isWide,
                bottom: !isWide,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isWide)
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 2),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: effectiveTheme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      YesPlayLyricPreferencesPanel(compact: darkSurface),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      sheetBody = ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isWide ? 400 : 520,
          maxHeight: size.height * 0.82,
        ),
        child: sheetBody,
      );

      return Theme(
        data: effectiveTheme,
        child: Align(
          alignment: isWide ? Alignment.bottomRight : Alignment.bottomCenter,
          child: Padding(
            padding: isWide
                ? const EdgeInsets.fromLTRB(20, 20, 24, 24)
                : EdgeInsets.zero,
            child: sheetBody,
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
