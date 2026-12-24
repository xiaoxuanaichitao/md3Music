import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'studio_click_spark.dart';
import 'studio_glass.dart';

class StudioFloatingDock extends StatelessWidget {
  const StudioFloatingDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.height,
    this.labelBehavior,
    this.iconBuilder,
    this.onSearchTap,
    this.onSearchLongPress,
  });

  static double heightFor(NavigationDestinationLabelBehavior? labels) =>
      labels == NavigationDestinationLabelBehavior.alwaysHide ? 58.0 : 68.0;

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final double? height;
  final NavigationDestinationLabelBehavior? labelBehavior;
  final Widget Function(int index, Widget icon)? iconBuilder;
  final VoidCallback? onSearchTap, onSearchLongPress;

  @override
  Widget build(BuildContext context) {
    if (destinations.isEmpty) return const SizedBox.shrink();
    final expressive = studioExpressiveSurfaceEnabled(context);
    if (expressive) return _buildExpressive(context);
    final theme = Theme.of(context);
    final palette = StudioGlassPalette.of(context);
    final labels = labelBehavior ?? theme.navigationBarTheme.labelBehavior ??
        NavigationDestinationLabelBehavior.alwaysShow;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth / destinations.length;
            return Stack(
              children: [
                Positioned.fill(
                  bottom: 6,
                  child: StudioGlassCard(
                    emphasized: true,
                    borderRadius: BorderRadius.circular(30),
                    child: const SizedBox.expand(),
                  ),
                ),
                AnimatedPositionedDirectional(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  start: width * selectedIndex,
                  width: width,
                  top: 6,
                  bottom: 12,
                  child: Container(
                    key: const ValueKey('studio-dock-indicator'),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: palette.pillFill,
                      shadows: [
                        BoxShadow(
                          color: palette.accent.withValues(alpha: .075),
                          blurRadius: 9,
                        ),
                      ],
                    ),
                  ),
                ),
                // 保留原底栏的等宽槽位。外层 SafeArea 已消费系统底部留白。
                NavigationBar(
                  height: height ?? heightFor(labels),
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  selectedIndex: selectedIndex,
                  animationDuration: duration,
                  labelBehavior: labels,
                  onDestinationSelected: onDestinationSelected,
                  destinations: [
                    for (var i = 0; i < destinations.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _item(i, labels, duration, palette),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildExpressive(BuildContext context) {
    final palette = StudioGlassPalette.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    Widget island(ShapeBorder shape, Widget child) => DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        color: palette.dark ? const Color(0xF018181B) : const Color(0xFFF4F7F6),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.dark ? .36 : .12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: LayoutBuilder(
                builder: (context, box) {
                  final count = destinations.length;
                  final width = math.min(box.maxWidth, 12.0 + count * 52 + 56);
                  final extra = math.min(56.0, (width - 12) * .21);
                  final base = (width - 12 - extra) / count;
                  return island(
                    const StadiumBorder(),
                    SizedBox(
                      width: width,
                      height: 60,
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < count; i++)
                              _expressiveItem(
                                i,
                                base,
                                extra,
                                duration,
                                palette,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (onSearchTap != null) ...[
              const SizedBox(width: 10),
              island(
                const CircleBorder(),
                SizedBox.square(
                  dimension: 60,
                  child: Tooltip(
                    message: '搜索',
                    triggerMode: TooltipTriggerMode.manual,
                    child: StudioClickSpark(
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onSearchTap,
                        onLongPress: onSearchLongPress,
                        child: Icon(
                          Icons.search_rounded,
                          color: palette.ink,
                          semanticLabel: '搜索',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _expressiveItem(
    int index,
    double base,
    double extra,
    Duration duration,
    StudioGlassPalette palette,
  ) {
    final item = destinations[index];
    final selected = index == selectedIndex;
    final icon = selected ? item.selectedIcon ?? item.icon : item.icon;
    final color = selected
        ? palette.accent
        : palette.ink.withValues(alpha: item.enabled ? .76 : .38);
    final tap = item.enabled ? () => onDestinationSelected(index) : null;
    final target = selected ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: target, end: target),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) =>
          SizedBox(width: base + extra * t, height: 48, child: child),
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        enabled: item.enabled,
        excludeSemantics: true,
        onTap: tap,
        child: Tooltip(
          message: item.tooltip ?? item.label,
          excludeFromSemantics: true,
          child: StudioClickSpark(
            enabled: item.enabled,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: tap,
              child: Container(
                key: selected ? const ValueKey('studio-dock-indicator') : null,
                decoration: selected
                    ? ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: palette.accent.withValues(alpha: .14),
                      )
                    : null,
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconTheme(
                        data: IconThemeData(color: color, size: 24),
                        child: iconBuilder?.call(index, icon) ?? icon,
                      ),
                      if (selected) ...[
                        const SizedBox(width: 5),
                        Text(
                          item.label,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int index, NavigationDestinationLabelBehavior labels,
      Duration duration, StudioGlassPalette palette) {
    final item = destinations[index];
    final selected = selectedIndex == index;
    final show = labels == NavigationDestinationLabelBehavior.alwaysShow ||
        (selected && labels == NavigationDestinationLabelBehavior.onlyShowSelected);
    final color = selected
        ? palette.accent
        : palette.ink.withValues(alpha: palette.dark ? .50 : .45);
    final icon = selected ? item.selectedIcon ?? item.icon : item.icon;
    final tap = item.enabled ? () => onDestinationSelected(index) : null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: item.enabled,
      label: item.label,
      excludeSemantics: true,
      onTap: tap,
      child: Tooltip(
        message: item.tooltip ?? item.label,
        excludeFromSemantics: true,
        child: StudioClickSpark(
          enabled: item.enabled,
          child: InkWell(
            onTap: tap,
            splashFactory: duration == Duration.zero ? NoSplash.splashFactory : null,
            highlightColor: duration == Duration.zero ? Colors.transparent : null,
            customBorder: const StadiumBorder(),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSlide(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      offset: selected ? const Offset(0, -.06) : Offset.zero,
                      child: AnimatedScale(
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        scale: selected ? 1.08 : 1,
                        child: IconTheme(
                          data: IconThemeData(color: color, size: 24),
                          child: iconBuilder?.call(index, icon) ?? icon,
                        ),
                      ),
                    ),
                    if (show)
                      Text(item.label, style: TextStyle(
                        color: color, fontSize: 11.5,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      )),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
