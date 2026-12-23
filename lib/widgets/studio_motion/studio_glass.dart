import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/build_flags.dart';
import '../../core/glass/glass_mode.dart';
import '../../providers/theme_provider.dart';

bool studioGlassEnabled(ThemeProvider? theme) =>
    theme != null && theme.taoToneStudioEnabled && !theme.useBackgroundImage &&
    !kTvBuild && !kLiquidGlassEnabled.value;

bool studioSurfaceEnabled(BuildContext context) =>
    context.select<ThemeProvider?, bool>(studioGlassEnabled);

class StudioGlassPalette {
  StudioGlassPalette.fromScheme(
    ColorScheme cs, {
    this.style = StudioCanvasStyle.pureWhite,
  }) : dark = cs.brightness == Brightness.dark,
        accent = cs.primary,
        ink = cs.onSurface,
        inkMuted = cs.onSurfaceVariant;

  factory StudioGlassPalette.of(BuildContext context) =>
      StudioGlassPalette.fromScheme(
        Theme.of(context).colorScheme,
        style: context.select<ThemeProvider?, StudioCanvasStyle>(
          (t) => t?.studioCanvasStyle ?? StudioCanvasStyle.pureWhite,
        ),
      );

  final StudioCanvasStyle style;
  bool get _lightSolid => !dark && style != StudioCanvasStyle.followTheme;

  final bool dark;
  final Color accent, ink, inkMuted;

  Color get canvasBase => style.colorFor(dark) ?? _canvasBase(dark);
  Color _canvasBase(bool night) => Color.alphaBlend(
    accent.withValues(alpha: night ? .08 : .045),
    night ? const Color(0xFF0C0F17) : const Color(0xFFF6F8FC),
  );
  Color get cardFill => _lightSolid
      ? Color.alphaBlend(accent.withValues(alpha: .02), const Color(0xFFF6F7FA))
      : Color.alphaBlend(
          accent.withValues(alpha: dark ? .10 : .04),
          dark ? const Color(0xBD171C28) : const Color(0xCCFFFFFF),
        );
  Color get cardFillStrong => _lightSolid
      ? Colors.white
      : Color.alphaBlend(
          accent.withValues(alpha: dark ? .16 : .08),
          dark ? const Color(0xD41D2434) : const Color(0xDEFFFFFF),
        );
  Color get border => _lightSolid
      ? Colors.black.withValues(alpha: .065)
      : Colors.white.withValues(alpha: dark ? .14 : .88);
  Color get hairline => dark
      ? Colors.white.withValues(alpha: .09)
      : accent.withValues(alpha: .10);
  Color get shadow => dark
      ? Colors.black.withValues(alpha: .36)
      : _lightSolid
          ? Colors.black.withValues(alpha: .055)
          : accent.withValues(alpha: .09);
  List<BoxShadow> get cardShadows => [
    BoxShadow(
      color: shadow,
      offset: const Offset(0, 6),
      blurRadius: _lightSolid ? 20 : 24,
      spreadRadius: _lightSolid ? 0 : -4,
    ),
    if (_lightSolid)
      BoxShadow(
        color: accent.withValues(alpha: .035),
        offset: const Offset(0, 2),
        blurRadius: 8,
      ),
  ];
  Color get pillFill => accent.withValues(alpha: dark ? .24 : .13);
}

class StudioGlassCanvas extends StatelessWidget {
  const StudioGlassCanvas({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = StudioGlassPalette.of(context);
    if (palette.style != StudioCanvasStyle.followTheme) {
      return IgnorePointer(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<Color?>(
            key: const ValueKey('studio-solid-canvas'),
            tween: ColorTween(end: palette.canvasBase),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (_, color, _) => ColoredBox(
              color: color!,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
    }
    final seed = context.select<ThemeProvider?, Color?>((t) => t?.studioSeedColor);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero : const Duration(milliseconds: 650);
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: seed ?? palette.accent),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (_, tint, _) => TweenAnimationBuilder<double>(
            tween: Tween<double>(end: palette.dark ? 1 : 0),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (_, night, _) {
              final base = night == (palette.dark ? 1 : 0)
                  ? palette.canvasBase
                  : Color.lerp(palette._canvasBase(false),
                      palette._canvasBase(true), night)!;
              return CustomPaint(
                painter: _Aurora(base, tint!, night),
                size: Size.infinite,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Aurora extends CustomPainter {
  const _Aurora(this.base, this.tint, this.night);
  final Color base, tint;
  final double night;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = base);
    void bloom(double x, double y, double radius, double strength) {
      final bounds = Rect.fromCircle(
        center: Offset(size.width * x, size.height * y),
        radius: size.longestSide * radius,
      );
      final gradient = RadialGradient(
        colors: [
          for (final f in const [1.0, .72, .19, 0.0])
            tint.withValues(alpha: strength * f),
        ],
        stops: const [0, .32, .72, 1],
      );
      canvas.drawRect(area, Paint()..shader = gradient.createShader(bounds));
    }
    bloom(.87, .06, .64, .15 + night * .09);
    bloom(.03, .51, .52, .095 + night * .065);
    bloom(.62, 1.08, .54, .07 + night * .05);
  }

  @override
  bool shouldRepaint(_Aurora old) =>
      base != old.base || tint != old.tint || night != old.night;
}

class StudioGlassCard extends StatelessWidget {
  const StudioGlassCard({
    super.key,
    required this.child,
    this.emphasized = false,
    this.blur = true,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.onTap,
    this.color,
  });

  final Widget child;
  final bool emphasized;
  /// 列表和网格可以仅绘制玻璃表面，避免每个子项都采样背景。
  final bool blur;
  final EdgeInsetsGeometry padding, margin;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;
  final Color? color;

  static final _blur = ImageFilter.blur(sigmaX: 14, sigmaY: 14);

  @override
  Widget build(BuildContext context) {
    final p = StudioGlassPalette.of(context);
    final fill = color ?? (emphasized ? p.cardFillStrong : p.cardFill);
    final content = Padding(padding: padding, child: child);
    final face = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: p.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(Colors.white.withValues(alpha: .045), fill),
            fill,
          ],
        ),
      ),
      child: onTap == null ? content : Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, child: content),
      ),
    );
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: p.cardShadows,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: blur ? BackdropFilter(filter: _blur, child: face) : face,
        ),
      ),
    );
  }
}

class StudioGlassCircleButton extends StatelessWidget {
  const StudioGlassCircleButton({
    super.key, required this.icon, required this.onPressed, this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: SizedBox.square(
      dimension: 40,
      child: StudioGlassCard(
        borderRadius: BorderRadius.circular(20),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          color: Theme.of(context).colorScheme.primary,
          icon: Icon(icon, size: 21),
        ),
      ),
    ),
  );
}

class StudioGlassPillTabs extends StatelessWidget {
  const StudioGlassPillTabs({
    super.key, required this.labels, required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    assert(labels.isNotEmpty && selectedIndex >= 0 && selectedIndex < labels.length);
    final p = StudioGlassPalette.of(context);
    return StudioGlassCard(
      borderRadius: BorderRadius.circular(40),
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              key: const ValueKey('studio-pill-indicator'),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(
                labels.length == 1 ? 0 : 2 * selectedIndex / (labels.length - 1) - 1, 0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: p.dark ? p.cardFillStrong : Colors.white,
                    shape: StadiumBorder(side: BorderSide(color: p.border)),
                    shadows: [BoxShadow(color: p.shadow, blurRadius: 8)],
                  ),
                ),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == selectedIndex,
                  child: TextButton(
                    onPressed: () => onChanged(i),
                    style: TextButton.styleFrom(
                      shape: const StadiumBorder(),
                      foregroundColor: i == selectedIndex ? p.accent : p.inkMuted,
                    ),
                    child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: i == selectedIndex
                          ? FontWeight.w800 : FontWeight.w500)),
                  ),
                ),
              ),
          ]),
        ],
      ),
    );
  }
}
