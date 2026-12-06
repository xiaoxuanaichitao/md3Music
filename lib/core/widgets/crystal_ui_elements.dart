import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/crystal_ui_theme.dart';

/// 「绯晶雅韵 UI」全局底纹画布：
///
/// 在无自定义壁纸时替代纯色底，以极轻量的静态矢量绘制呈现：
/// - 柔和径向雪花石膏/曜石辉光；
/// - 极细星轨弧线与节点圆环；
/// - 角落细线几何脉络（`○──┐`）；
/// - 稀疏星尘菱形晶屑（绯红 / 香槟金 / 冰晶银）。
/// 全静态 + `RepaintBoundary` 缓存为单层光栅，日常零帧率开销。
class CrystalAmbientBackground extends StatelessWidget {
  const CrystalAmbientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final cs = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _CrystalAmbientPainter(
          brightness: brightness,
          surface: cs.surface,
          primary: cs.primary,
          gold: brightness == Brightness.light
              ? CrystalPalette.lightGold
              : CrystalPalette.darkGold,
          ink: cs.onSurface,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _CrystalAmbientPainter extends CustomPainter {
  const _CrystalAmbientPainter({
    required this.brightness,
    required this.surface,
    required this.primary,
    required this.gold,
    required this.ink,
  });

  final Brightness brightness;
  final Color surface;
  final Color primary;
  final Color gold;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final bool isLight = brightness == Brightness.light;
    final Rect bounds = Offset.zero & size;

    // 1. 柔和中心高光渐变底色
    final Color centerColor = isLight
        ? CrystalPalette.lightCanvasCenter
        : CrystalPalette.darkCanvasCenter;
    final Color edgeColor = surface;
    final Paint bgPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.18, -0.15),
        radius: 1.05,
        colors: [centerColor, edgeColor],
      ).createShader(bounds);
    canvas.drawRect(bounds, bgPaint);

    // 2. 极细星轨圆弧（呼应参考图中央晶石外圈星轨）
    final double minDim = math.min(size.width, size.height);
    final Offset orbitCenter = Offset(size.width * 0.22, size.height * 0.34);
    final Paint orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = ink.withValues(alpha: isLight ? 0.08 : 0.10);

    final double r1 = minDim * 0.30;
    final double r2 = minDim * 0.39;
    canvas.drawArc(
      Rect.fromCircle(center: orbitCenter, radius: r1),
      -math.pi * 0.72,
      math.pi * 1.15,
      false,
      orbitPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: orbitCenter, radius: r2),
      math.pi * 0.12,
      math.pi * 0.85,
      false,
      orbitPaint..color = gold.withValues(alpha: isLight ? 0.14 : 0.16),
    );

    // 3. 角落极简折线电路脉络（○──┐）
    final Paint circuitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = ink.withValues(alpha: isLight ? 0.10 : 0.12);
    final Paint nodeFill = Paint()
      ..style = PaintingStyle.fill
      ..color = edgeColor;

    // 右上角细线
    final Offset trStart = Offset(size.width - 28, 74);
    final Path trPath = Path()
      ..moveTo(trStart.dx, trStart.dy)
      ..lineTo(trStart.dx, trStart.dy + 34)
      ..lineTo(trStart.dx - 18, trStart.dy + 52)
      ..lineTo(trStart.dx - 18, trStart.dy + 84);
    canvas.drawPath(trPath, circuitPaint);
    canvas.drawCircle(trStart, 2.6, nodeFill);
    canvas.drawCircle(trStart, 2.6, circuitPaint);

    // 左下角细线
    final Offset blStart = Offset(24, size.height - 148);
    final Path blPath = Path()
      ..moveTo(blStart.dx, blStart.dy)
      ..lineTo(blStart.dx + 22, blStart.dy)
      ..lineTo(blStart.dx + 36, blStart.dy + 14)
      ..lineTo(blStart.dx + 36, blStart.dy + 42);
    canvas.drawPath(blPath, circuitPaint);
    canvas.drawCircle(blStart, 2.4, nodeFill);
    canvas.drawCircle(blStart, 2.4, circuitPaint);

    // 4. 稀疏浮尘菱形晶屑（固定种子，位置克制、不干扰阅读）
    const List<(double fx, double fy, double s, int kind)> specks = [
      (0.11, 0.16, 3.0, 0),
      (0.86, 0.19, 3.4, 1),
      (0.76, 0.28, 2.4, 2),
      (0.15, 0.54, 2.6, 1),
      (0.90, 0.51, 3.2, 0),
      (0.28, 0.76, 2.8, 2),
      (0.82, 0.78, 3.0, 1),
      (0.62, 0.14, 2.2, 2),
      (0.42, 0.87, 2.5, 0),
    ];

    for (final (fx, fy, s, kind) in specks) {
      final Offset c = Offset(size.width * fx, size.height * fy);
      final Color speckColor = switch (kind) {
        0 => primary.withValues(alpha: isLight ? 0.32 : 0.42),
        1 => gold.withValues(alpha: isLight ? 0.36 : 0.40),
        _ => ink.withValues(alpha: isLight ? 0.16 : 0.22),
      };
      final Path diamond = Path()
        ..moveTo(c.dx, c.dy - s)
        ..lineTo(c.dx + s * 0.75, c.dy)
        ..lineTo(c.dx, c.dy + s)
        ..lineTo(c.dx - s * 0.75, c.dy)
        ..close();
      canvas.drawPath(diamond, Paint()..color = speckColor);
    }
  }

  @override
  bool shouldRepaint(covariant _CrystalAmbientPainter oldDelegate) {
    return oldDelegate.brightness != brightness ||
        oldDelegate.surface != surface ||
        oldDelegate.primary != primary ||
        oldDelegate.gold != gold ||
        oldDelegate.ink != ink;
  }
}

/// 底部导航栏 / 侧边栏的「绯晶棱面菱形指示器」：
///
/// 呼应参考图中「CONTINUE」绯红切面菱形按钮，替代圆润胶囊，
/// 上下四切面带微弱明暗反光与香槟金细线边。
class CrystalNavDiamondPainter extends CustomPainter {
  const CrystalNavDiamondPainter({
    required this.isLight,
    required this.primary,
    required this.gold,
  });

  final bool isLight;
  final Color primary;
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double cx = w / 2;
    final double cy = h / 2;
    final double rx = w * 0.48;
    final double ry = h * 0.46;

    final Offset top = Offset(cx, cy - ry);
    final Offset right = Offset(cx + rx, cy);
    final Offset bottom = Offset(cx, cy + ry);
    final Offset left = Offset(cx - rx, cy);
    final Offset center = Offset(cx, cy);

    final Color topLight = Color.lerp(primary, Colors.white, isLight ? 0.22 : 0.18)!;
    final Color bottomDeep = Color.lerp(primary, Colors.black, isLight ? 0.28 : 0.34)!;
    final Color leftMid = Color.lerp(primary, Colors.white, 0.08)!;
    final Color rightDark = Color.lerp(primary, Colors.black, 0.14)!;

    void drawFacet(Offset a, Offset b, Offset c, Color color) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    drawFacet(left, top, center, topLight);
    drawFacet(top, right, center, leftMid);
    drawFacet(left, center, bottom, rightDark);
    drawFacet(center, right, bottom, bottomDeep);

    // 细线高光棱边
    final Path outline = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = gold.withValues(alpha: 0.72),
    );
    // 横向切面中线微光
    canvas.drawLine(
      Offset(left.dx + 3, cy),
      Offset(right.dx - 3, cy),
      Paint()
        ..strokeWidth = 0.5
        ..color = Colors.white.withValues(alpha: 0.24),
    );
  }

  @override
  bool shouldRepaint(covariant CrystalNavDiamondPainter oldDelegate) {
    return oldDelegate.isLight != isLight ||
        oldDelegate.primary != primary ||
        oldDelegate.gold != gold;
  }
}

/// 切面绯红菱形主按钮（致敬参考图「CONTINUE / 继续游戏」菱形宝石交互视觉）。
class CrystalFacetedButton extends StatelessWidget {
  const CrystalFacetedButton({
    super.key,
    required this.title,
    this.subtitle,
    this.onTap,
    this.height = 46,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isLight = theme.brightness == Brightness.light;
    final Color primary = theme.colorScheme.primary;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: CustomPaint(
          painter: CrystalNavDiamondPainter(
            isLight: isLight,
            primary: primary,
            gold: gold,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 3.4,
                    height: 1.1,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.86),
                      fontSize: 9.5,
                      letterSpacing: 1.4,
                      height: 1.1,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 矢量晶簇徽章（用于设置页实时预览卡，致敬参考图中央虹彩水晶 + 绯红核心 + 星轨电路）。
class CrystalClusterEmblem extends StatelessWidget {
  const CrystalClusterEmblem({
    super.key,
    required this.isLight,
    this.size = 112,
    this.accentColor,
  });

  final bool isLight;
  final double size;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final Color core = accentColor ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CrystalClusterPainter(isLight: isLight, accent: core),
      ),
    );
  }
}

class _CrystalClusterPainter extends CustomPainter {
  const _CrystalClusterPainter({
    required this.isLight,
    required this.accent,
  });

  final bool isLight;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset c = Offset(w * 0.5, h * 0.5);
    final double u = math.min(w, h) / 100.0;

    final Color ink = isLight ? CrystalPalette.lightInk : CrystalPalette.darkInk;
    final Color gold = isLight ? CrystalPalette.lightGold : CrystalPalette.darkGold;
    final Color crimson = accent;
    final Color crimsonDeep = Color.lerp(accent, Colors.black, 0.34)!;

    // 1. 外圈星轨细线与微小节点
    final Paint orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = ink.withValues(alpha: isLight ? 0.34 : 0.38);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 37 * u),
      -math.pi * 0.82,
      math.pi * 1.12,
      false,
      orbitPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 42 * u),
      math.pi * 0.16,
      math.pi * 0.72,
      false,
      orbitPaint..color = ink.withValues(alpha: isLight ? 0.22 : 0.28),
    );

    // 上下垂直电路短线与空心圆端
    final Offset topNode = Offset(c.dx - 4 * u, 7 * u);
    canvas.drawLine(
      Offset(c.dx - 4 * u, 18 * u),
      topNode,
      orbitPaint..color = ink.withValues(alpha: isLight ? 0.30 : 0.36),
    );
    canvas.drawCircle(
      topNode,
      2.2 * u,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = ink.withValues(alpha: 0.45),
    );

    // 2. 虹彩冰晶簇（左、右、中三片尖晶）
    void drawShard(List<Offset> pts, List<Color> colors) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      path.close();
      final rect = path.getBounds();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(rect),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = ink.withValues(alpha: isLight ? 0.55 : 0.45),
      );
    }

    // 左侧晶柱
    drawShard(
      [
        Offset(c.dx - 23 * u, c.dy - 14 * u),
        Offset(c.dx - 11 * u, c.dy - 24 * u),
        Offset(c.dx - 5 * u, c.dy + 18 * u),
        Offset(c.dx - 16 * u, c.dy + 12 * u),
      ],
      isLight
          ? const [Color(0xFFEAF2FA), Color(0xFFF3DFEE), Color(0xFFC9D5E6)]
          : const [Color(0xFF3E4B5E), Color(0xFF4C394E), Color(0xFF262D3B)],
    );

    // 右侧晶柱
    drawShard(
      [
        Offset(c.dx + 14 * u, c.dy - 27 * u),
        Offset(c.dx + 24 * u, c.dy - 10 * u),
        Offset(c.dx + 15 * u, c.dy + 16 * u),
        Offset(c.dx + 4 * u, c.dy + 22 * u),
      ],
      isLight
          ? const [Color(0xFFFFFFFF), Color(0xFFDCE8F6), Color(0xFFE9D8EA)]
          : const [Color(0xFF4B5B73), Color(0xFF2D3648), Color(0xFF45344A)],
    );

    // 中央主晶柱
    drawShard(
      [
        Offset(c.dx - 3 * u, c.dy - 36 * u),
        Offset(c.dx + 10 * u, c.dy - 10 * u),
        Offset(c.dx + 1 * u, c.dy + 34 * u),
        Offset(c.dx - 11 * u, c.dy - 4 * u),
      ],
      isLight
          ? const [Color(0xFFFFFFFF), Color(0xFFE4EEF9), Color(0xFFD2C7DF)]
          : const [Color(0xFF667894), Color(0xFF3A4458), Color(0xFF2A2433)],
    );

    // 3. 中央绯红宝石核心（切面四边菱形 + 鎏金丝环）
    final Offset rTop = Offset(c.dx, c.dy - 14 * u);
    final Offset rRight = Offset(c.dx + 8.5 * u, c.dy + 1 * u);
    final Offset rBottom = Offset(c.dx, c.dy + 15 * u);
    final Offset rLeft = Offset(c.dx - 8.5 * u, c.dy + 1 * u);
    final Offset rMid = Offset(c.dx, c.dy + 1 * u);

    void drawCoreFacet(Offset a, Offset b, Offset d, Color color) {
      final p = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = color);
    }

    drawCoreFacet(rLeft, rTop, rMid, Color.lerp(crimson, Colors.white, 0.22)!);
    drawCoreFacet(rTop, rRight, rMid, crimson);
    drawCoreFacet(rLeft, rMid, rBottom, Color.lerp(crimson, Colors.black, 0.14)!);
    drawCoreFacet(rMid, rRight, rBottom, crimsonDeep);

    // 香槟金缠绕饰环
    final Path filigree = Path()
      ..moveTo(c.dx - 11 * u, c.dy + 8 * u)
      ..cubicTo(
        c.dx - 12 * u,
        c.dy - 8 * u,
        c.dx + 12 * u,
        c.dy - 14 * u,
        c.dx + 10 * u,
        c.dy + 5 * u,
      );
    canvas.drawPath(
      filigree,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = gold,
    );
  }

  @override
  bool shouldRepaint(covariant _CrystalClusterPainter oldDelegate) =>
      oldDelegate.isLight != isLight || oldDelegate.accent != accent;
}

/// 设置页「绯晶雅韵 UI」实时预览卡：
///
/// 完整复刻参考图的双栏高雅构图（左侧星轨晶簇、右侧 `•───` 导航项 +
/// 切面绯红菱形「CONTINUE · 继续播放」按钮 + 底部 `ARCHIVE //` 元信息细线）。
class CrystalUiPreviewCard extends StatelessWidget {
  const CrystalUiPreviewCard({
    super.key,
    required this.enabled,
    required this.onToggle,
  });

  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isLight = theme.brightness == Brightness.light;
    final Color canvasColor = isLight
        ? CrystalPalette.lightCanvas
        : CrystalPalette.darkCanvas;
    final Color ink = isLight ? CrystalPalette.lightInk : CrystalPalette.darkInk;
    final Color inkMuted = isLight
        ? CrystalPalette.lightInkMuted
        : CrystalPalette.darkInkMuted;
    final Color primary = enabled
        ? theme.colorScheme.primary
        : (isLight ? CrystalPalette.lightCrimson : CrystalPalette.darkCrimson);
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;
    final Color borderColor = enabled
        ? primary.withValues(alpha: 0.78)
        : (isLight ? CrystalPalette.lightHairline : CrystalPalette.darkHairline);

    Widget buildMenuLine(String en, String zh, {bool accent = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.2),
        child: Row(
          children: [
            Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(
                color: accent ? primary : inkMuted,
                shape: BoxShape.circle,
              ),
            ),
            Container(
              width: 14,
              height: 0.8,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              color: (accent ? primary : inkMuted).withValues(alpha: 0.65),
            ),
            Text(
              en,
              style: TextStyle(
                color: accent ? primary : ink,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              zh,
              style: TextStyle(
                color: accent ? primary.withValues(alpha: 0.85) : inkMuted,
                fontSize: 9.5,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          customBorder: const BeveledRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          child: Ink(
            decoration: ShapeDecoration(
              color: canvasColor,
              shape: BeveledRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(10)),
                side: BorderSide(
                  color: borderColor,
                  width: enabled ? 1.3 : 0.9,
                ),
              ),
            ),
            child: ClipPath(
              clipper: const ShapeBorderClipper(
                shape: BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CrystalAmbientPainter(
                        brightness: isLight
                            ? Brightness.light
                            : Brightness.dark,
                        surface: canvasColor,
                        primary: primary,
                        gold: gold,
                        ink: ink,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CrystalClusterEmblem(
                              isLight: isLight,
                              size: 104,
                              accentColor: primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  buildMenuLine('DISCOVER', '发现', accent: true),
                                  buildMenuLine('LIBRARY', '曲库'),
                                  buildMenuLine('SETTINGS', '设置'),
                                  const SizedBox(height: 8),
                                  CrystalFacetedButton(
                                    title: 'CONTINUE',
                                    subtitle: enabled ? '绯晶雅韵 · 已启用' : '点击启用绯晶雅韵',
                                    height: 40,
                                    onTap: onToggle,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: 0.7,
                          color: gold.withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isLight
                                  ? 'ARCHIVE // 凝霜绯晶 · ALABASTER'
                                  : 'ARCHIVE // 曜石绯晶 · OBSIDIAN',
                              style: TextStyle(
                                color: inkMuted,
                                fontSize: 9,
                                letterSpacing: 1.0,
                              ),
                            ),
                            Text(
                              enabled ? 'ACTIVE' : 'PREVIEW',
                              style: TextStyle(
                                color: enabled ? primary : inkMuted,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
