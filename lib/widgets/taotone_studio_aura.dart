import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';

/// 固定在滚动区背后的顶光，只消费已提取的封面色，不重复解码封面。
class TaoToneStudioAura extends StatelessWidget {
  const TaoToneStudioAura({super.key});

  @override
  Widget build(BuildContext context) {
    final tint = context.select<ThemeProvider?, Color?>((theme) {
      if (theme == null) return const Color(0xFFE85D88);
      if (!theme.taoToneStudioEnabled || theme.useBackgroundImage) return null;
      return theme.coverSeedColor ?? theme.effectiveSeedColor;
    });
    if (tint == null) return const SizedBox.shrink();

    final peak = Theme.of(context).brightness == Brightness.dark ? 0.22 : 0.13;
    final decoration = BoxDecoration(
      gradient: RadialGradient(
        center: Alignment.topCenter,
        radius: 1,
        colors: [
          tint.withValues(alpha: peak),
          tint.withValues(alpha: peak * 0.38),
          tint.withValues(alpha: 0),
        ],
        stops: const [0, 0.55, 1],
      ),
    );
    return IgnorePointer(
      child: SizedBox(
        height: 260,
        width: double.infinity,
        child: RepaintBoundary(
          child: MediaQuery.disableAnimationsOf(context)
              ? DecoratedBox(decoration: decoration)
              : AnimatedContainer(
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.easeOutCubic,
                  decoration: decoration,
                ),
        ),
      ),
    );
  }
}
