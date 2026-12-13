import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 唱片与标签同步转动，环境反光固定在唱盘上方。
class VinylTurntable extends StatefulWidget {
  const VinylTurntable({
    super.key,
    required this.isPlaying,
    required this.artwork,
    required this.size,
    required this.accentColor,
    this.onTap,
  });

  final bool isPlaying;
  final Widget artwork;
  final double size;
  final Color accentColor;
  final VoidCallback? onTap;

  @override
  State<VinylTurntable> createState() => _VinylTurntableState();
}

class _VinylTurntableState extends State<VinylTurntable>
    with TickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  );
  late final _arm = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _pivot = _arm
      .drive(CurveTween(curve: Curves.easeInOutCubic))
      .drive(Tween<double>(begin: 0, end: 0.032));
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncMotion();
  }

  @override
  void didUpdateWidget(VinylTurntable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) _syncMotion();
  }

  void _syncMotion() {
    if (_reduceMotion || !widget.isPlaying) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      // repeat 从当前相位续转，暂停、恢复都不重设唱片角度。
      _spin.repeat();
    }
    if (_reduceMotion) {
      _arm.value = widget.isPlaying ? 1 : 0;
    } else if (widget.isPlaying) {
      _arm.forward();
    } else {
      _arm.reverse();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _arm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox.square(
        dimension: widget.size,
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FractionallySizedBox(
                  widthFactor: 0.91,
                  heightFactor: 0.91,
                  alignment: const Alignment(-0.6, 0.6),
                  child: CustomPaint(
                    foregroundPainter: const _Reflections(),
                    child: RotationTransition(
                      turns: _spin,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _Record(widget.accentColor),
                          child: FractionallySizedBox(
                            widthFactor: 0.54,
                            heightFactor: 0.54,
                            child: ClipOval(child: widget.artwork),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: RotationTransition(
                    // 轴心在正方形的 (88%, 12%)，与画笔坐标一致。
                    alignment: const Alignment(0.76, -0.76),
                    turns: _pivot,
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _Tonearm(widget.accentColor)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _steel = SweepGradient(
  colors: [
    Color(0xff777883), Color(0xfffaf5ec), Color(0xff64616b),
    Color(0xffc2c1c8), Color(0xff484750), Color(0xfffefcf6),
    Color(0xff777883),
  ],
);

class _Record extends CustomPainter {
  const _Record(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint();
    canvas.drawCircle(center, r, paint..shader = _steel.createShader(Offset.zero & size));
    paint.shader = null;
    canvas.drawCircle(center, r * 0.988, paint..color = const Color(0xff121116));
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.003;
    for (var i = 0; i < 48; i++) {
      paint.color = i % 8 == 0 ? Colors.white24 : const Color(0x18e5dfe9);
      final groove = Rect.fromCircle(center: center, radius: r * (0.596 + i * 0.008));
      canvas.drawArc(groove, i * 1.7, math.pi * 1.985, false, paint);
    }
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(center, r * 0.568, paint..color = accent);
    canvas.drawCircle(center, r * 0.553, paint..color = const Color(0xff241c22));
  }

  @override
  bool shouldRepaint(_Record oldDelegate) => accent != oldDelegate.accent;
}

class _Reflections extends CustomPainter {
  const _Reflections();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    const sheen = SweepGradient(
      colors: [
        Colors.transparent, Color(0x18fff5f0), Color(0x44fff5f0),
        Color(0x0affffff), Colors.transparent, Colors.transparent,
        Color(0x14ffffff), Color(0x39ede5ff), Color(0x0affffff),
        Colors.transparent, Colors.transparent,
      ],
      stops: [0, 0.08, 0.116, 0.16, 0.21, 0.5, 0.58, 0.616, 0.66, 0.71, 1],
    );
    final paint = Paint()
      ..shader = sheen.createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.41;
    canvas.drawCircle(center, r * 0.78, paint);
    paint
      ..style = PaintingStyle.fill
      ..shader = _steel.createShader(Rect.fromCircle(center: center, radius: r * 0.04));
    canvas.drawCircle(center, r * 0.04, paint);
    paint.shader = null;
    canvas.drawCircle(center, r * 0.019, paint..color = Colors.black87);
  }

  @override
  bool shouldRepaint(_Reflections oldDelegate) => false;
}

class _Tonearm extends CustomPainter {
  const _Tonearm(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // 在 1000 × 1000 的画板中绘制，包含外摆时的唱头与阴影。
    canvas.save();
    canvas.scale(size.width / 1000);
    const pivot = Offset(880, 120);
    final arm = Path()
      ..moveTo(880, 120)
      ..cubicTo(909, 218, 977, 379, 973, 474)
      ..quadraticBezierTo(972, 504, 966, 531);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 28
      ..color = Colors.black54
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawPath(arm.shift(const Offset(-6, 10)), paint);
    paint.maskFilter = null;
    for (final (width, dx, color) in const [
      (23.0, 0.0, Color(0xff393840)),
      (18.0, 0.0, Color(0xff999ca6)),
      (10.0, -3.0, Color(0xffe4e2dc)),
      (3.0, -4.0, Colors.white),
      (2.0, 6.0, Color(0xff53515b)),
    ]) {
      canvas.drawPath(
        arm.shift(Offset(dx, 0)),
        paint
          ..strokeWidth = width
          ..color = color,
      );
    }

    paint.style = PaintingStyle.fill;
    canvas.drawCircle(pivot, 79, paint..color = Colors.black54);
    for (final radius in [72.0, 52.0, 25.0]) {
      final rect = Rect.fromCircle(center: pivot, radius: radius);
      canvas.drawCircle(pivot, radius, paint..shader = _steel.createShader(rect));
      paint.shader = null;
      canvas.drawCircle(pivot, radius - 6, paint..color = const Color(0xff36353c));
    }
    canvas.drawCircle(pivot, 15, paint..color = const Color(0xffc9c8cc));
    canvas.drawRect(const Rect.fromLTWH(870, 118, 20, 4), paint..color = Colors.black54);

    canvas.translate(966, 530);
    canvas.rotate(0.24);
    const body = Rect.fromLTWH(-23, -13, 46, 80);
    final shell = RRect.fromRectAndRadius(body, const Radius.circular(8));
    const chrome = LinearGradient(
      colors: [Color(0xff66616a), Color(0xfffaf4ec), Color(0xff777780), Color(0xff292932)],
    );
    canvas.drawRRect(shell.shift(const Offset(-5, 8)), paint..color = Colors.black45);
    canvas.drawRRect(shell, paint..shader = chrome.createShader(body));
    paint.shader = null;
    canvas.drawRect(const Rect.fromLTWH(-20, 44, 40, 17), paint..color = accent);
    canvas.drawCircle(const Offset(0, 6), 5, paint..color = Colors.black54);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Tonearm oldDelegate) => accent != oldDelegate.accent;
}
