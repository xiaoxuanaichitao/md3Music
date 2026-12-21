import 'package:material_ui/material_ui.dart';

import '../../core/build_flags.dart';
import 'studio_glare_card.dart';

class StudioSpotlightCard extends StatelessWidget {
  const StudioSpotlightCard({
    super.key,
    required this.child,
    this.color,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.pressScale = 0.988,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final double pressScale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final base = color ?? scheme.surfaceContainerLow;
    const peach = Color(0xFFFFB59C);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          width: 0.8,
          color: scheme.onSurface.withValues(alpha: dark ? 0.14 : 0.09),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(Colors.white.withValues(alpha: dark ? 0.05 : 0.36), base),
            base,
            Color.alphaBlend(peach.withValues(alpha: dark ? 0.09 : 0.16), base),
          ],
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (kTvBuild || MediaQuery.disableAnimationsOf(context)) {
      return ClipRRect(borderRadius: borderRadius, child: surface);
    }
    return StudioPointerSurface(
      radius: borderRadius,
      color: dark ? peach : const Color(0xFFE85D88),
      pressScale: pressScale,
      child: surface,
    );
  }
}
