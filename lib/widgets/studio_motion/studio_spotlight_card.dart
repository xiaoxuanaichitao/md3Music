import 'package:material_ui/material_ui.dart';

import '../../core/build_flags.dart';
import 'studio_glare_card.dart';
import 'studio_glass.dart';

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
    final palette = StudioGlassPalette.of(context);
    final surface = StudioGlassCard(
      color: color,
      borderRadius: borderRadius,
      padding: padding,
      child: child,
    );
    if (kTvBuild || MediaQuery.disableAnimationsOf(context)) {
      return ClipRRect(borderRadius: borderRadius, child: surface);
    }
    return StudioPointerSurface(
      radius: borderRadius,
      color: palette.accent,
      pressScale: pressScale,
      child: surface,
    );
  }
}
