import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class ExpressiveSquircleBorder extends OutlinedBorder {
  const ExpressiveSquircleBorder({this.radius = 32, super.side})
    : assert(radius >= 0);
  final double radius;

  @override
  ExpressiveSquircleBorder copyWith({BorderSide? side, double? radius}) =>
      ExpressiveSquircleBorder(
        radius: radius ?? this.radius,
        side: side ?? this.side,
      );

  @override
  ShapeBorder scale(double t) =>
      copyWith(radius: math.max(0, radius * t), side: side.scale(t));

  // Cubic shoulders tangent to a circular arc. Reduce the 60% smoothing
  // when adjacent corners would overlap on the shorter edge.
  Path _path(Rect rect, double requested) {
    if (rect.isEmpty) return Path();
    if (requested <= 0) return Path()..addRect(rect);
    final budget = rect.shortestSide / 2;
    final r = math.min(requested, budget);
    final p = math.min(1.6 * r, budget);
    final angle = (p / r - 1) * math.pi / 4;
    final dx = r * (1 - math.sin(angle));
    final dy = r * (1 - math.cos(angle));
    final shoulder = p - dx - r * math.tan(angle / 2) * math.cos(angle);
    final path = Path();
    const directions = [
      Offset(1, 0),
      Offset(0, 1),
      Offset(-1, 0),
      Offset(0, -1),
    ];
    final corners = [
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
      rect.topLeft,
    ];
    void cubic(Offset a, Offset b, Offset c) =>
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    for (var i = 0; i < 4; i++) {
      final u = directions[i], v = directions[(i + 1) % 4], corner = corners[i];
      final start = corner - u * p;
      final end = corner + v * p;
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      if (angle > 0) {
        cubic(
          start + u * (2 * shoulder / 3),
          start + u * shoulder,
          corner - u * dx + v * dy,
        );
      }
      path.arcToPoint(corner - u * dy + v * dx, radius: Radius.circular(r));
      if (angle > 0) {
        cubic(end - v * shoulder, end - v * (2 * shoulder / 3), end);
      }
    }
    return path..close();
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect, radius);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.strokeInset), radius - side.strokeInset);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    final offset = side.strokeOffset / 2;
    canvas.drawPath(
      _path(rect.inflate(offset), radius + offset),
      side.toPaint(),
    );
  }
}

class ExpressiveCookieClipper extends CustomClipper<Path> {
  const ExpressiveCookieClipper();
  @override
  Path getClip(Size size) {
    final center = size.center(Offset.zero);
    final path = Path();
    for (var i = 0; i < 24; i++) {
      Offset point(double step, double scale) =>
          center +
          Offset.fromDirection(
            step * math.pi / 12,
            size.shortestSide * .5 * scale,
          );
      final start = point(i - .5, .94);
      if (i == 0) path.moveTo(start.dx, start.dy);
      final control = point(i.toDouble(), i.isEven ? 1.065 : .835);
      final end = point(i + .5, .94);
      path.quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    }
    return path..close();
  }

  @override
  bool shouldReclip(ExpressiveCookieClipper oldClipper) => false;
}

class WavyCircularProgressRing extends StatelessWidget {
  const WavyCircularProgressRing({
    super.key,
    required this.progress,
    this.phase = 0,
    this.size = 46,
    this.color,
    this.trackColor,
  });
  final double progress, phase, size;
  final Color? color, trackColor;
  @override
  Widget build(BuildContext context) {
    final accent = color ?? Theme.of(context).colorScheme.primary;
    return CustomPaint(
      size: Size.square(size),
      painter: _WavePainter(
        progress.clamp(0.0, 1.0),
        phase,
        accent,
        trackColor ?? accent.withValues(alpha: .17),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.progress, this.phase, this.color, this.track);
  final double progress, phase;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final unit = size.shortestSide / 46;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2 * unit
      ..color = track;
    canvas.drawCircle(center, 21 * unit, paint);
    if (progress == 0) return;
    final path = Path();
    final steps = (progress * 144).ceil();
    for (var i = 0; i <= steps; i++) {
      final a = 2 * math.pi * progress * i / steps;
      final point =
          center +
          Offset.fromDirection(
            a - math.pi / 2,
            (21 + .8 * math.sin(12 * a + phase)) * unit,
          );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path, paint..color = color);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.color != color ||
      old.track != track;
}

class StudioExpressiveSplitActions extends StatelessWidget {
  const StudioExpressiveSplitActions({
    super.key,
    required this.onPlayAll,
    required this.onShuffle,
    this.trailing,
    this.primaryBackground,
    this.primaryForeground,
    this.secondaryBackground,
    this.secondaryForeground,
  });
  final VoidCallback onPlayAll, onShuffle;
  final Widget? trailing;
  final Color? primaryBackground,
      primaryForeground,
      secondaryBackground,
      secondaryForeground;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    Widget action(bool play) {
      const outer = Radius.circular(999), inner = Radius.circular(8);
      return Expanded(
        child: FilledButton(
          onPressed: play ? onPlayAll : onShuffle,
          style:
              FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                backgroundColor: play
                    ? primaryBackground ?? cs.primary
                    : secondaryBackground ?? cs.primaryContainer,
                foregroundColor: play
                    ? primaryForeground ?? cs.onPrimary
                    : secondaryForeground ?? cs.onPrimaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.horizontal(
                    start: play ? outer : inner,
                    end: play ? inner : outer,
                  ),
                ),
              ).copyWith(
                foregroundBuilder: (context, states, child) => reduced
                    ? child!
                    : AnimatedScale(
                        scale: states.contains(WidgetState.pressed) ? .96 : 1,
                        duration: const Duration(milliseconds: 210),
                        curve: Curves.easeOutBack,
                        child: child,
                      ),
              ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(play ? Icons.play_arrow_rounded : Icons.shuffle_rounded),
                const SizedBox(width: 6),
                Text(play ? '播放全部' : '随机播放'),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        action(true),
        const SizedBox(width: 3),
        action(false),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          SizedBox.square(dimension: 48, child: trailing),
        ],
      ],
    );
  }
}
