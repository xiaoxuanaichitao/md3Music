import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

class StudioMovingBorder extends StatelessWidget {
  const StudioMovingBorder({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.borderWidth = 1.2,
    this.baseColor,
    this.glowColor,
    this.active = false,
    this.duration = const Duration(milliseconds: 3800),
  }) : assert(borderWidth > 0);

  final Widget child;
  final BorderRadius borderRadius;
  final double borderWidth;
  final Color? baseColor;
  final Color? glowColor;
  final bool active;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final running = active && !MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: _BorderLayer(border: this, running: running),
            ),
          ),
        ),
      ],
    );
  }
}

class _BorderLayer extends StatefulWidget {
  const _BorderLayer({required this.border, required this.running});
  final StudioMovingBorder border;
  final bool running;

  @override
  State<_BorderLayer> createState() => _BorderLayerState();
}

class _BorderLayerState extends State<_BorderLayer>
    with SingleTickerProviderStateMixin {
  AnimationController? _phase;

  void _sync() {
    if (!widget.running) {
      _phase?.stop();
      return;
    }
    final phase = _phase ??= AnimationController(vsync: this);
    phase.duration = widget.border.duration;
    phase.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_BorderLayer old) {
    super.didUpdateWidget(old);
    if (old.running != widget.running ||
        old.border.duration != widget.border.duration) {
      _sync();
    }
  }

  @override
  void dispose() {
    _phase?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BorderPainter(widget.border, widget.running ? _phase : null,
        Theme.of(context).colorScheme.primary),
  );
}

class _BorderPainter extends CustomPainter {
  _BorderPainter(this.border, this.phase, this.accent) : super(repaint: phase);
  final Color accent;

  final StudioMovingBorder border;
  final Animation<double>? phase;
  RRect? _outline;
  PathMetric? _metric;

  @override
  void paint(Canvas canvas, Size size) {
    final width = border.borderWidth;
    if (size.shortestSide <= width) return;
    final rrect = border.borderRadius.toRRect(Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = border.baseColor ?? accent.withValues(alpha: .20);
    canvas.drawRRect(rrect, paint);
    if (phase == null || phase!.isCompleted) return;
    if (_outline != rrect) {
      _outline = rrect;
      final path = Path()..addRRect(rrect);
      _metric = path.computeMetrics().first;
    }
    final metric = _metric!;
    final distance = phase!.value * metric.length;
    final head = metric.getTangentForOffset(distance)?.position;
    if (head == null) return;
    final glow = border.glowColor ?? accent;
    final tail = math.min(84.0, metric.length * 0.17);
    paint.strokeCap = StrokeCap.round;
    // 在路径起点两侧连续采样，尾迹随圆角转弯。
    var previous = head;
    for (var i = 1; i <= 24; i++) {
      final offset = ((distance - tail * i / 24) % metric.length)
          .clamp(0.0, metric.length)
          .toDouble();
      final tangent = metric.getTangentForOffset(offset);
      if (tangent == null) continue;
      final point = tangent.position;
      final strength = 1 - (i - 1) / 24;
      paint.color = glow.withValues(alpha: glow.a * strength * strength);
      canvas.drawLine(point, previous, paint);
      previous = point;
    }
    final halo = RadialGradient(
      colors: [glow.withValues(alpha: glow.a * 0.48), glow.withValues(alpha: 0)],
    ).createShader(Rect.fromCircle(center: head, radius: 12));
    canvas.drawCircle(head, 12, Paint()..shader = halo);
    canvas.drawCircle(
      head,
      width * 1.35,
      Paint()..color = Color.lerp(glow, Colors.white, 0.56)!,
    );
  }

  @override
  bool shouldRepaint(_BorderPainter old) =>
      old.phase != phase || old.accent != accent ||
      old.border.borderRadius != border.borderRadius ||
      old.border.borderWidth != border.borderWidth ||
      old.border.baseColor != border.baseColor ||
      old.border.glowColor != border.glowColor;
}
