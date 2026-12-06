import 'package:material_ui/material_ui.dart';

/// 「绯晶雅韵 UI」色板定义：
///
/// 灵感源自高雅极简晶石审美：
/// - 浅色「凝霜绯晶」：高明度雪花石膏白底 + 切面绯红宝石主色 + 香槟金细线 + 冰晶紫蓝光泽 + 炭墨字色；
/// - 深色「曜石绯晶」：深邃曜石绒黑底 + 耀光绯红主色 + 鎏金细线 + 冰银高光 + 珠白字色。
class CrystalPalette {
  const CrystalPalette._();

  // ===== 浅色：凝霜绯晶 =====
  static const Color lightCanvas = Color(0xFFFAF9F7);
  static const Color lightCanvasCenter = Color(0xFFFFFFFF);
  static const Color lightSurfaceLow = Color(0xFFF6F4F2);
  static const Color lightSurfaceContainer = Color(0xFFF2EFEC);
  static const Color lightSurfaceHigh = Color(0xFFECE7E4);
  static const Color lightSurfaceHighest = Color(0xFFE5DFDC);

  static const Color lightCrimson = Color(0xFF9E132E);
  static const Color lightCrimsonBright = Color(0xFFC42342);
  static const Color lightCrimsonDeep = Color(0xFF69081B);
  static const Color lightCrimsonSoft = Color(0xFFF6E3E7);

  static const Color lightGold = Color(0xFFB5925B);
  static const Color lightGoldSoft = Color(0xFFF3ECE0);
  static const Color lightQuartz = Color(0xFF6A7E99);
  static const Color lightQuartzSoft = Color(0xFFE8EEF6);

  static const Color lightInk = Color(0xFF231E21);
  static const Color lightInkMuted = Color(0xFF6A6166);
  static const Color lightHairline = Color(0xFFDCD5D2);
  static const Color lightOutline = Color(0xFFA69C9E);

  // ===== 深色：曜石绯晶 =====
  static const Color darkCanvas = Color(0xFF0E0C10);
  static const Color darkCanvasCenter = Color(0xFF16131A);
  static const Color darkSurfaceLow = Color(0xFF141117);
  static const Color darkSurfaceContainer = Color(0xFF1A161E);
  static const Color darkSurfaceHigh = Color(0xFF221D27);
  static const Color darkSurfaceHighest = Color(0xFF2B2531);

  static const Color darkCrimson = Color(0xFFDE3354);
  static const Color darkCrimsonBright = Color(0xFFF25573);
  static const Color darkCrimsonDeep = Color(0xFF8C1028);
  static const Color darkCrimsonSoft = Color(0xFF3A1520);

  static const Color darkGold = Color(0xFFD4B47C);
  static const Color darkGoldSoft = Color(0xFF2B241A);
  static const Color darkQuartz = Color(0xFFA0B7D6);
  static const Color darkQuartzSoft = Color(0xFF1F2733);

  static const Color darkInk = Color(0xFFF3EEF0);
  static const Color darkInkMuted = Color(0xFFA89EA4);
  static const Color darkHairline = Color(0xFF342D38);
  static const Color darkOutline = Color(0xFF635968);
}

/// 「绯晶雅韵 UI」主题构建器：生成高雅切面几何、细线描边与精致字距的 [ThemeData]。
class CrystalUiTheme {
  const CrystalUiTheme._();

  /// 将任意种子色调校为高雅晶石宝石主色（保留用户色相，保证浅/深底色上的清晰对比度）。
  static Color _resolveAccent(Color? accentSeed, {required bool isLight}) {
    if (accentSeed == null ||
        accentSeed.toARGB32() == CrystalPalette.lightCrimson.toARGB32() ||
        accentSeed.toARGB32() == CrystalPalette.darkCrimson.toARGB32()) {
      return isLight ? CrystalPalette.lightCrimson : CrystalPalette.darkCrimson;
    }
    final hsl = HSLColor.fromColor(accentSeed);
    final double sat = hsl.saturation < 0.08
        ? hsl.saturation
        : hsl.saturation.clamp(isLight ? 0.42 : 0.48, isLight ? 0.80 : 0.86);
    final double light = isLight
        ? hsl.lightness.clamp(0.30, 0.44)
        : hsl.lightness.clamp(0.54, 0.68);
    return hsl.withSaturation(sat).withLightness(light).toColor();
  }

  /// 构建「绯晶雅韵」专属 [ColorScheme]（支持跟随自定义/封面/动态主题色换色）。
  static ColorScheme buildColorScheme({
    required Brightness brightness,
    Color? accentSeed,
    bool useOledBlack = false,
    Color? textColor,
  }) {
    final bool isLight = brightness == Brightness.light;
    final Color primary = _resolveAccent(accentSeed, isLight: isLight);
    final Color primaryContainer = isLight
        ? Color.lerp(primary, CrystalPalette.lightCanvas, 0.86)!
        : Color.lerp(primary, CrystalPalette.darkCanvas, 0.76)!;
    final Color onPrimaryContainer = isLight
        ? Color.lerp(primary, Colors.black, 0.32)!
        : Color.lerp(primary, Colors.white, 0.78)!;
    final Color inversePrimary = _resolveAccent(accentSeed, isLight: !isLight);

    ColorScheme scheme = isLight
        ? ColorScheme(
            brightness: Brightness.light,
            primary: primary,
            onPrimary: Colors.white,
            primaryContainer: primaryContainer,
            onPrimaryContainer: onPrimaryContainer,
            secondary: CrystalPalette.lightGold,
            onSecondary: Colors.white,
            secondaryContainer: primaryContainer,
            onSecondaryContainer: primary,
            tertiary: CrystalPalette.lightQuartz,
            onTertiary: Colors.white,
            tertiaryContainer: CrystalPalette.lightQuartzSoft,
            onTertiaryContainer: const Color(0xFF29384D),
            error: const Color(0xFFB3261E),
            onError: Colors.white,
            errorContainer: const Color(0xFFF9DEDC),
            onErrorContainer: const Color(0xFF410E0B),
            surface: CrystalPalette.lightCanvas,
            onSurface: CrystalPalette.lightInk,
            surfaceContainerLowest: CrystalPalette.lightCanvasCenter,
            surfaceContainerLow: CrystalPalette.lightSurfaceLow,
            surfaceContainer: CrystalPalette.lightSurfaceContainer,
            surfaceContainerHigh: CrystalPalette.lightSurfaceHigh,
            surfaceContainerHighest: CrystalPalette.lightSurfaceHighest,
            onSurfaceVariant: CrystalPalette.lightInkMuted,
            outline: CrystalPalette.lightOutline,
            outlineVariant: CrystalPalette.lightHairline,
            shadow: const Color(0x14000000),
            scrim: const Color(0x66000000),
            inverseSurface: CrystalPalette.darkSurfaceContainer,
            onInverseSurface: CrystalPalette.darkInk,
            inversePrimary: inversePrimary,
            surfaceTint: Colors.transparent,
          )
        : ColorScheme(
            brightness: Brightness.dark,
            primary: primary,
            onPrimary: Colors.white,
            primaryContainer: primaryContainer,
            onPrimaryContainer: onPrimaryContainer,
            secondary: CrystalPalette.darkGold,
            onSecondary: const Color(0xFF231A0B),
            secondaryContainer: primaryContainer,
            onSecondaryContainer: onPrimaryContainer,
            tertiary: CrystalPalette.darkQuartz,
            onTertiary: const Color(0xFF101D2D),
            tertiaryContainer: CrystalPalette.darkQuartzSoft,
            onTertiaryContainer: const Color(0xFFD9E6F7),
            error: const Color(0xFFF2B8B5),
            onError: const Color(0xFF601410),
            errorContainer: const Color(0xFF8C1D18),
            onErrorContainer: const Color(0xFFF9DEDC),
            surface: useOledBlack ? Colors.black : CrystalPalette.darkCanvas,
            onSurface: CrystalPalette.darkInk,
            surfaceContainerLowest: useOledBlack
                ? Colors.black
                : const Color(0xFF0A080C),
            surfaceContainerLow: useOledBlack
                ? const Color(0xFF0A090C)
                : CrystalPalette.darkSurfaceLow,
            surfaceContainer: useOledBlack
                ? const Color(0xFF0F0D12)
                : CrystalPalette.darkSurfaceContainer,
            surfaceContainerHigh: useOledBlack
                ? const Color(0xFF16131A)
                : CrystalPalette.darkSurfaceHigh,
            surfaceContainerHighest: useOledBlack
                ? const Color(0xFF1F1A24)
                : CrystalPalette.darkSurfaceHighest,
            onSurfaceVariant: CrystalPalette.darkInkMuted,
            outline: CrystalPalette.darkOutline,
            outlineVariant: CrystalPalette.darkHairline,
            shadow: const Color(0x33000000),
            scrim: const Color(0x99000000),
            inverseSurface: CrystalPalette.lightCanvas,
            onInverseSurface: CrystalPalette.lightInk,
            inversePrimary: inversePrimary,
            surfaceTint: Colors.transparent,
          );

    if (textColor != null) {
      scheme = scheme.copyWith(
        onSurface: textColor,
        onSurfaceVariant: Color.lerp(textColor, scheme.surface, 0.28)!,
      );
    }
    return scheme;
  }

  /// 构建「绯晶雅韵」全局统一字体体系：
  /// 轻盈克制的字重（w400 / w500）搭配舒展字距，消除设置页、收藏页等内页与绯晶主栏的粗重割裂感。
  static TextTheme _buildCrystalTextTheme(
    TextTheme base,
    ColorScheme cs, {
    String? fontFamily,
  }) {
    TextStyle? refine(
      TextStyle? s, {
      double? size,
      FontWeight? weight,
      double? letterSpacing,
      double? height,
      Color? color,
    }) {
      return (s ?? const TextStyle()).copyWith(
        fontFamily: fontFamily ?? s?.fontFamily,
        fontSize: size ?? s?.fontSize,
        fontWeight: weight ?? s?.fontWeight,
        letterSpacing: letterSpacing ?? s?.letterSpacing,
        height: height ?? s?.height,
        color: color ?? s?.color,
      );
    }

    return base.copyWith(
      displayLarge: refine(
        base.displayLarge,
        weight: FontWeight.w300,
        letterSpacing: 1.6,
        color: cs.onSurface,
      ),
      displayMedium: refine(
        base.displayMedium,
        weight: FontWeight.w300,
        letterSpacing: 1.4,
        color: cs.onSurface,
      ),
      displaySmall: refine(
        base.displaySmall,
        weight: FontWeight.w400,
        letterSpacing: 1.2,
        color: cs.onSurface,
      ),
      headlineLarge: refine(
        base.headlineLarge,
        weight: FontWeight.w400,
        letterSpacing: 1.2,
        color: cs.onSurface,
      ),
      headlineMedium: refine(
        base.headlineMedium,
        weight: FontWeight.w500,
        letterSpacing: 1.0,
        color: cs.onSurface,
      ),
      headlineSmall: refine(
        base.headlineSmall,
        size: 20,
        weight: FontWeight.w500,
        letterSpacing: 1.0,
        color: cs.onSurface,
      ),
      titleLarge: refine(
        base.titleLarge,
        size: 19,
        weight: FontWeight.w500,
        letterSpacing: 1.2,
        color: cs.onSurface,
      ),
      titleMedium: refine(
        base.titleMedium,
        size: 14.5,
        weight: FontWeight.w500,
        letterSpacing: 0.7,
        color: cs.onSurface,
      ),
      titleSmall: refine(
        base.titleSmall,
        size: 13,
        weight: FontWeight.w500,
        letterSpacing: 0.8,
        color: cs.onSurface,
      ),
      bodyLarge: refine(
        base.bodyLarge,
        size: 14.5,
        weight: FontWeight.w400,
        letterSpacing: 0.45,
        height: 1.4,
        color: cs.onSurface,
      ),
      bodyMedium: refine(
        base.bodyMedium,
        size: 13,
        weight: FontWeight.w400,
        letterSpacing: 0.35,
        height: 1.4,
        color: cs.onSurface,
      ),
      bodySmall: refine(
        base.bodySmall,
        size: 11.5,
        weight: FontWeight.w400,
        letterSpacing: 0.35,
        height: 1.35,
        color: cs.onSurfaceVariant,
      ),
      labelLarge: refine(
        base.labelLarge,
        size: 12.5,
        weight: FontWeight.w500,
        letterSpacing: 1.0,
        color: cs.onSurface,
      ),
      labelMedium: refine(
        base.labelMedium,
        size: 11.5,
        weight: FontWeight.w500,
        letterSpacing: 0.9,
        color: cs.onSurfaceVariant,
      ),
      labelSmall: refine(
        base.labelSmall,
        size: 10.5,
        weight: FontWeight.w400,
        letterSpacing: 0.9,
        color: cs.onSurfaceVariant,
      ),
    );
  }

  /// 在基础 [ThemeData] 上叠加「绯晶雅韵」组件几何、全局字体与细线规范：
  /// 切角（Beveled）容器、0.85px 细线描边、轻盈留白与精致字距。
  static ThemeData applyToTheme(
    ThemeData base, {
    required Brightness brightness,
    String? fontFamily,
  }) {
    final cs = base.colorScheme;
    final bool isLight = brightness == Brightness.light;
    final Color goldAccent = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;
    final Color subtleBorder = Color.lerp(
      cs.outlineVariant,
      goldAccent,
      isLight ? 0.22 : 0.28,
    )!;
    final Color crimsonRim = Color.lerp(cs.primary, goldAccent, 0.25)!;
    final TextTheme crystalText = _buildCrystalTextTheme(
      base.textTheme,
      cs,
      fontFamily: fontFamily,
    );
    final TextTheme crystalPrimaryText = _buildCrystalTextTheme(
      base.primaryTextTheme,
      cs,
      fontFamily: fontFamily,
    );

    const bevelCard = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
    );
    const bevelButton = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
    );
    const bevelChip = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
    );
    const bevelDialog = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );

    return base.copyWith(
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: cs.primary.withValues(alpha: 0.05),
      textTheme: crystalText,
      primaryTextTheme: crystalPrimaryText,
      cardTheme: CardThemeData(
        elevation: 0,
        color: cs.surfaceContainerLowest.withValues(alpha: isLight ? 0.92 : 0.88),
        surfaceTintColor: Colors.transparent,
        shape: bevelCard.copyWith(
          side: BorderSide(color: subtleBorder, width: 0.85),
        ),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: cs.surface.withValues(alpha: isLight ? 0.88 : 0.86),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 1.4,
        ),
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: cs.surface.withValues(alpha: isLight ? 0.94 : 0.92),
        surfaceTintColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        indicatorColor: Colors.transparent,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: Colors.white, size: 22);
          }
          return IconThemeData(color: cs.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final baseStyle = base.navigationBarTheme.labelTextStyle?.resolve(
            states,
          );
          if (states.contains(WidgetState.selected)) {
            return (baseStyle ?? const TextStyle(fontSize: 12)).copyWith(
              color: cs.primary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
              fontFamily: fontFamily,
            );
          }
          return (baseStyle ?? const TextStyle(fontSize: 12)).copyWith(
            color: cs.onSurfaceVariant,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.5,
            fontFamily: fontFamily,
          );
        }),
      ),
      navigationRailTheme: base.navigationRailTheme.copyWith(
        backgroundColor: cs.surface.withValues(alpha: isLight ? 0.92 : 0.90),
        selectedIconTheme: const IconThemeData(color: Colors.white, size: 22),
        unselectedIconTheme: IconThemeData(
          color: cs.onSurfaceVariant,
          size: 22,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return cs.onSurface.withValues(alpha: 0.12);
            }
            return cs.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return cs.onSurface.withValues(alpha: 0.38);
            }
            return cs.onPrimary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return BorderSide.none;
            return BorderSide(
              color: crimsonRim.withValues(alpha: 0.7),
              width: 0.9,
            );
          }),
          shape: const WidgetStatePropertyAll(bevelButton),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontWeight: FontWeight.w500,
              letterSpacing: 1.4,
              fontFamily: fontFamily,
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(bevelButton),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.5),
                width: 0.8,
              );
            }
            return BorderSide(color: subtleBorder, width: 0.95);
          }),
          foregroundColor: WidgetStatePropertyAll(cs.onSurface),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontWeight: FontWeight.w500,
              letterSpacing: 1.2,
              fontFamily: fontFamily,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(bevelChip),
          foregroundColor: WidgetStatePropertyAll(cs.primary),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontWeight: FontWeight.w500,
              letterSpacing: 1.0,
              fontFamily: fontFamily,
            ),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 2,
        shape: bevelButton.copyWith(
          side: BorderSide(color: goldAccent.withValues(alpha: 0.65), width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: isLight ? 4 : 8,
        shape: bevelDialog.copyWith(
          side: BorderSide(color: subtleBorder, width: 1),
        ),
        barrierColor: Colors.black54,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: BeveledRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          side: BorderSide(color: subtleBorder, width: 0.9),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: cs.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: isLight ? 3 : 6,
        shape: bevelCard.copyWith(
          side: BorderSide(color: subtleBorder, width: 0.9),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: cs.surfaceContainerLowest,
        selectedColor: cs.primaryContainer,
        shape: bevelChip,
        side: BorderSide(color: subtleBorder, width: 0.85),
      ),
      dividerTheme: DividerThemeData(
        color: subtleBorder.withValues(alpha: 0.8),
        thickness: 0.75,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        trackHeight: 2.5,
        activeTrackColor: cs.primary,
        inactiveTrackColor: cs.outlineVariant.withValues(alpha: 0.55),
        thumbColor: cs.primary,
        overlayColor: cs.primary.withValues(alpha: 0.14),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.outlineVariant.withValues(alpha: 0.45),
        linearMinHeight: 2.2,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return cs.onSurface.withValues(alpha: 0.35);
          }
          if (states.contains(WidgetState.selected)) return Colors.white;
          return cs.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return cs.primary;
          return cs.surfaceContainerHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return goldAccent.withValues(alpha: 0.55);
          }
          return subtleBorder;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return cs.primary;
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: BorderSide(color: subtleBorder, width: 1.2),
        shape: const BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: cs.primary,
        dividerColor: subtleBorder.withValues(alpha: 0.65),
        labelColor: cs.primary,
        unselectedLabelColor: cs.onSurfaceVariant,
        labelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
          fontFamily: fontFamily,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          letterSpacing: 0.8,
          fontFamily: fontFamily,
        ),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        selectedColor: cs.primary,
        selectedTileColor: cs.primaryContainer.withValues(alpha: 0.45),
        titleTextStyle: crystalText.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.55,
          color: cs.onSurface,
        ),
        subtitleTextStyle: crystalText.bodySmall?.copyWith(
          letterSpacing: 0.35,
          color: cs.onSurfaceVariant,
        ),
      ),
    );
  }
}
