import 'package:material_ui/material_ui.dart';

class StudioCountUp extends StatelessWidget {
  const StudioCountUp({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.duration = const Duration(milliseconds: 620),
  });

  final int value;
  final String Function(int) formatter;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    Widget label(int n) => Text(
      formatter(n),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (MediaQuery.disableAnimationsOf(context) || duration == Duration.zero) {
      return label(value);
    }
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      curve: Curves.easeOutCubic,
      duration: duration,
      builder: (_, n, _) => label(n),
    );
  }
}
