import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/build_flags.dart';
import '../../core/glass/glass_mode.dart';
import '../../providers/theme_provider.dart';

const studioPeach = Color(0xFFFFB59C);

/// 页面在监听玻璃模式的 builder 中调用，切换时同步恢复原布局。
bool studioSurfaceEnabled(BuildContext context) {
  final enabled = context.select<ThemeProvider?, bool>(
    (t) => t?.taoToneStudioEnabled ?? false,
  );
  final blocked = context.select<ThemeProvider?, bool>(
    (t) => t == null || t.useBackgroundImage || t.crystalUiEnabled,
  );
  return enabled && !blocked && !kTvBuild && !kLiquidGlassEnabled.value;
}

class StudioStage extends StatelessWidget {
  const StudioStage({
    super.key,
    required this.tint,
    required this.child,
    this.profile = false,
  });

  final Color tint;
  final Widget child;
  final bool profile;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            const Color(0xFF17131B),
            profile ? const Color(0xFF241A26) : const Color(0xFF221924),
          ],
        ),
      ),
      child: CustomPaint(painter: _Lighting(tint, profile), child: child),
    );
  }
}

class _Lighting extends CustomPainter {
  const _Lighting(this.tint, this.profile);
  final Color tint;
  final bool profile;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(profile ? 27 : w - (w >= 640 ? 88 : 70), profile ? 17 : h * .46);
    final warm = Color.lerp(tint, studioPeach, .46)!;
    final area = Offset.zero & size;
    final glow = Rect.fromCircle(center: center, radius: h * .86);
    canvas.drawRect(area, Paint()..shader = RadialGradient(
      colors: [warm.withValues(alpha: .43), warm.withValues(alpha: 0)],
    ).createShader(glow));
    if (profile) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8;
      for (var i = 1; i <= 23; i++) {
        ring.color = studioPeach.withValues(alpha: i % 5 == 0 ? .2 : .065);
        canvas.drawCircle(center, 45 + i * 5.0, ring);
      }
      return;
    }

    final lamp = Rect.fromCenter(
      center: Offset(w / 2, 1), width: w * .32, height: 2,
    );
    final beam = Path()
      ..moveTo(lamp.left, 0)
      ..lineTo(lamp.right, 0)
      ..lineTo(w, h * .78)
      ..lineTo(0, h * .78)
      ..close();
    canvas.drawPath(beam, Paint()..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [studioPeach.withValues(alpha: .23), warm.withValues(alpha: 0)],
    ).createShader(beam.getBounds()));
    canvas.drawRRect(RRect.fromRectAndRadius(lamp, const Radius.circular(1)), Paint()..shader = LinearGradient(
      colors: [warm.withValues(alpha: 0), const Color(0xFFFFE2C9), warm.withValues(alpha: 0)],
    ).createShader(lamp));
  }

  @override
  bool shouldRepaint(_Lighting old) => tint != old.tint || profile != old.profile;
}
