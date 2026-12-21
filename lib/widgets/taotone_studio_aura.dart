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
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaQuery.disableAnimationsOf(context)
                  ? DecoratedBox(decoration: decoration)
                  : AnimatedContainer(
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      decoration: decoration,
                    ),
              CustomPaint(painter: _Aurora(tint, peak)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Aurora extends CustomPainter {
  const _Aurora(this.tint, this.peak);
  final Color tint;
  final double peak;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final peach = Color.lerp(tint, const Color(0xFFFFB59C), 0.68)!;
    for (final (x, y, angle, color) in [
      (0.26, 0.12, 0.16, tint),
      (0.73, 0.18, -0.18, peach),
    ]) {
      canvas.save();
      canvas.translate(size.width * x, size.height * y);
      canvas.scale(size.width * 0.48, size.height * 0.56);
      canvas.rotate(angle);
      canvas.scale(1, 0.64);
      const bounds = Rect.fromLTRB(-1, -1, 1, 1);
      final shader = RadialGradient(
        radius: 0.5,
        colors: [
          color.withValues(alpha: peak * 0.66),
          color.withValues(alpha: peak * 0.29),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.46, 1],
      ).createShader(bounds);
      canvas.drawOval(bounds, Paint()..shader = shader);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Aurora old) => old.tint != tint || old.peak != peak;
}
