import 'package:material_ui/material_ui.dart';

import 'studio_click_spark.dart';

class StudioFloatingDock extends StatelessWidget {
  const StudioFloatingDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.height,
    this.labelBehavior,
    this.iconBuilder,
  });

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final double? height;
  final NavigationDestinationLabelBehavior? labelBehavior;
  final Widget Function(int index, Widget icon)? iconBuilder;

  @override
  Widget build(BuildContext context) {
    if (destinations.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final labels = labelBehavior ?? theme.navigationBarTheme.labelBehavior ??
        NavigationDestinationLabelBehavior.alwaysShow;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final glow = Color.lerp(const Color(0xFFFFB59C), theme.colorScheme.primary, .2)!;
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
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF1B1720) : const Color(0xF7FFFBF8),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        width: .9,
                        color: dark ? const Color(0x45FFB59C) : const Color(0x21A5533F),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x22702F23),
                          blurRadius: 14,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedPositionedDirectional(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  start: width * selectedIndex,
                  width: width,
                  top: 4,
                  bottom: 10,
                  child: Container(
                    key: const ValueKey('studio-dock-indicator'),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: glow.withValues(alpha: dark ? .23 : .42),
                      shadows: [BoxShadow(color: glow.withValues(alpha: .17), blurRadius: 9)],
                    ),
                  ),
                ),
                // 保留原底栏的等宽槽位。外层 SafeArea 已消费系统底部留白。
                NavigationBar(
                  height: height ??
                      (labels == NavigationDestinationLabelBehavior.alwaysHide ? 44 : 64),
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
                        child: _item(context, i, labels, duration, dark),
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

  Widget _item(BuildContext context, int index,
      NavigationDestinationLabelBehavior labels, Duration duration, bool dark) {
    final item = destinations[index];
    final selected = selectedIndex == index;
    final show = labels == NavigationDestinationLabelBehavior.alwaysShow ||
        (selected && labels == NavigationDestinationLabelBehavior.onlyShowSelected);
    final color = selected
        ? (dark ? const Color(0xFFFFD3C2) : const Color(0xFF682D24))
        : Theme.of(context).colorScheme.onSurfaceVariant;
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
                          data: IconThemeData(color: color, size: 22),
                          child: iconBuilder?.call(index, icon) ?? icon,
                        ),
                      ),
                    ),
                    if (show)
                      Text(item.label, style: TextStyle(
                        color: color, fontSize: 11,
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
