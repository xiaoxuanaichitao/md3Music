import 'package:material_ui/material_ui.dart';

class StudioShinyText extends StatelessWidget {
  const StudioShinyText({
    super.key,
    required this.child,
    this.active = false,
    this.color,
  });

  final Widget child;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (!active || MediaQuery.disableAnimationsOf(context)) return child;
    return _Sweep(color: color ?? Theme.of(context).colorScheme.primary, child: child);
  }
}

class _Sweep extends StatefulWidget {
  const _Sweep({required this.child, required this.color});
  final Widget child;
  final Color color;

  @override
  State<_Sweep> createState() => _SweepState();
}

class _SweepState extends State<_Sweep> with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );

  @override
  void initState() {
    super.initState();
    _phase.forward();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _phase,
    child: widget.child,
    builder: (_, child) {
      if (_phase.isCompleted) return child!;
      final x = -1.8 + 3.6 * _phase.value;
      final color = widget.color;
      return ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment(x - 0.55, -0.55),
          end: Alignment(x + 0.55, 0.55),
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: 0.46),
            Color.lerp(color, Colors.white, 0.65)!.withValues(alpha: 0.78),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.38, 0.52, 1],
        ).createShader(rect),
        child: child,
      );
    },
  );
}
