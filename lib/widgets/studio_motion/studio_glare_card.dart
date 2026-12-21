import 'package:material_ui/material_ui.dart';

import '../../core/build_flags.dart';

class StudioGlareCard extends StatelessWidget {
  const StudioGlareCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.maxTilt = 0.06,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double maxTilt;

  @override
  Widget build(BuildContext context) {
    if (kTvBuild || MediaQuery.disableAnimationsOf(context)) {
      return ClipRRect(borderRadius: borderRadius, child: child);
    }
    return StudioPointerSurface(
      radius: borderRadius,
      tilt: maxTilt,
      color: Colors.white,
      child: child,
    );
  }
}

/// 两种表面共用固定的命中区域，避免倾斜后的坐标反馈到下一次采样。
class StudioPointerSurface extends StatefulWidget {
  const StudioPointerSurface({
    super.key,
    required this.child,
    required this.radius,
    required this.color,
    this.tilt,
    this.pressScale = 1,
  });

  final Widget child;
  final BorderRadius radius;
  final Color color;
  final double? tilt;
  final double pressScale;

  @override
  State<StudioPointerSurface> createState() => _PointerSurfaceState();
}

class _PointerSurfaceState extends State<StudioPointerSurface>
    with SingleTickerProviderStateMixin {
  late final _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );
  Offset _point = Offset.zero;
  int? _pointer;
  bool _pressed = false;

  void _track(Offset position) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    setState(() {
      _point = Offset(
        (2 * position.dx / size.width - 1).clamp(-1.0, 1.0).toDouble(),
        (2 * position.dy / size.height - 1).clamp(-1.0, 1.0).toDouble(),
      );
    });
    if (!_light.isCompleted &&
        (!_light.isAnimating || _light.status == AnimationStatus.reverse)) {
      _light.forward();
    }
  }

  void _release() {
    _pointer = null;
    if (_light.status == AnimationStatus.reverse) return;
    if (_light.value == 0) {
      _light.stop();
      return;
    }
    _light.animateBack(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (e) {
        _pressed = e.down;
        _track(e.localPosition);
      },
      onHover: (e) {
        _pressed = false;
        _track(e.localPosition);
      },
      onExit: (_) => _release(),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          _pointer = e.pointer;
          _pressed = true;
          _track(e.localPosition);
        },
        onPointerMove: (e) {
          if (_pointer == e.pointer) _track(e.localPosition);
        },
        onPointerUp: (e) {
          if (_pointer == e.pointer) _release();
        },
        onPointerCancel: (e) {
          if (_pointer == e.pointer) _release();
        },
        child: AnimatedBuilder(
          animation: _light,
          child: widget.child,
          builder: (context, child) {
            final t = _light.value;
            final tilt = (widget.tilt ?? 0) * t;
            final transform = Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(-_point.dy * tilt)
              ..rotateY(_point.dx * tilt);
            if (_pressed && widget.pressScale != 1) {
              final scale = 1 - (1 - widget.pressScale) * t;
              transform.multiply(Matrix4.diagonal3Values(scale, scale, 1.0));
            }
            return Transform(
              transform: transform,
              transformHitTests: false,
              alignment: Alignment.center,
              child: ClipRRect(
                borderRadius: widget.radius,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    child!,
                    if (t > 0)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _Light(_point, t, widget.color, widget.tilt != null),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Light extends CustomPainter {
  const _Light(this.point, this.t, this.color, this.silk);
  final Offset point;
  final double t;
  final Color color;
  final bool silk;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Alignment(point.dx, point.dy);
    Color light(double alpha) => color.withValues(alpha: alpha * t);
    final glow = RadialGradient(
      center: center,
      radius: silk ? 0.85 : 1.25,
      colors: [light(0.23), light(0.09), light(0)],
      stops: const [0, 0.36, 1],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = glow);
    if (!silk) return;
    final stripe = LinearGradient(
      begin: Alignment(point.dx - 0.6, point.dy - 0.45),
      end: Alignment(point.dx + 0.6, point.dy + 0.45),
      colors: [light(0), light(0.09), light(0.01), light(0.055), light(0)],
      stops: const [0, 0.42, 0.5, 0.57, 1],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = stripe);
  }

  @override
  bool shouldRepaint(_Light old) =>
      old.point != point || old.t != t || old.color != color || old.silk != silk;
}
