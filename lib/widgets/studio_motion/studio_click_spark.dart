import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class StudioClickSpark extends StatelessWidget {
  const StudioClickSpark({
    super.key,
    required this.child,
    this.color,
    this.sparkCount = 8,
    this.sparkRadius = 22,
    this.sparkSize = 9,
    this.enabled = true,
  });

  final Widget child;
  final Color? color;
  final int sparkCount;
  final double sparkRadius;
  final double sparkSize;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.disableAnimationsOf(context)) return child;
    return _Burst(effect: this);
  }
}

class _Burst extends StatefulWidget {
  const _Burst({required this.effect});
  final StudioClickSpark effect;

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  AnimationController? _phase;
  Offset? _origin;

  AnimationController _createPhase() {
    return AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _origin = null);
      }
    });
  }

  void _trigger(Offset origin) {
    final phase = _phase ??= _createPhase();
    setState(() => _origin = origin);
    phase.forward(from: 0);
  }

  @override
  void dispose() {
    _phase?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (event) => _trigger(event.localPosition),
    child: Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        widget.effect.child,
        if (_origin != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                    painter: _Rays(widget.effect, _origin!, _phase!,
                        widget.effect.color ?? Theme.of(context).colorScheme.primary),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Rays extends CustomPainter {
  _Rays(this.effect, this.origin, this.phase, this.color) : super(repaint: phase);
  final Color color;
  final StudioClickSpark effect;
  final Offset origin;
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOut.transform(phase.value);
    final radius = effect.sparkRadius * t;
    final length = effect.sparkSize * (1 - t);
    final paint = Paint()
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: color.a * (1 - t * t));
    for (var i = 0; i < effect.sparkCount; i++) {
      final dir = Offset.fromDirection(2 * math.pi * i / effect.sparkCount);
      canvas.drawLine(origin + dir * radius, origin + dir * (radius + length), paint);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.origin != origin || old.effect != effect || old.color != color;
}
