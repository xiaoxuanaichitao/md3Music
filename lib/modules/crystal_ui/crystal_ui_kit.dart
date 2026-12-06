import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../providers/theme_provider.dart';

/// 读取当前上下文是否开启「绯晶雅韵 UI」。
///
/// 在独立组件测试（未挂载 [ThemeProvider]）中安全回落为 `false`，不抛异常。
bool isCrystalUi(BuildContext context, {bool listen = true}) {
  try {
    final tp = listen
        ? context.watch<ThemeProvider?>()
        : context.read<ThemeProvider?>();
    return tp?.crystalUiEnabled ?? false;
  } on ProviderNotFoundException {
    return false;
  }
}

/// 按当前明暗主题返回香槟金细线色。
Color crystalGoldColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.light
      ? CrystalPalette.lightGold
      : CrystalPalette.darkGold;
}

/// 按当前明暗主题返回精致切角卡片底色（雪花石膏 / 曜石微透层）。
Color crystalCardSurface(BuildContext context, {bool emphasized = false}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final bool isLight = theme.brightness == Brightness.light;
  if (emphasized) {
    return Color.alphaBlend(
      cs.primaryContainer.withValues(alpha: isLight ? 0.42 : 0.34),
      cs.surfaceContainerLowest.withValues(alpha: isLight ? 0.94 : 0.90),
    );
  }
  return cs.surfaceContainerLowest.withValues(alpha: isLight ? 0.90 : 0.84);
}

/// 绯晶雅韵旋转菱形装饰标记（45° 切面宝石微标）。
class CrystalDiamond extends StatelessWidget {
  const CrystalDiamond({
    super.key,
    this.size = 6.0,
    this.color,
    this.hollow = false,
  });

  final double size;
  final Color? color;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    final Color effective = color ?? Theme.of(context).colorScheme.primary;
    return Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: hollow ? Colors.transparent : effective,
          border: hollow ? Border.all(color: effective, width: 1.0) : null,
        ),
      ),
    );
  }
}

/// 全站统一的绯晶雅韵编辑风区块标题栏：`♦ EN // 中文标题 [count] ──────── [trailing]`。
///
/// 与发现页 [CrystalDiscoverSectionHeader] 共用同一视觉语法：
/// - 左侧 45° 主题色菱形（可替换/附加折叠箭头 [leading]）；
/// - 追踪字距的英文大号标签 + `//` + 精致中文标题；
/// - 可选切角数量徽章 [count]；
/// - 香槟金 0.7px 水平延伸细线；
/// - 右侧可选操作控件 [trailing]。
class CrystalSectionHeader extends StatelessWidget {
  const CrystalSectionHeader({
    super.key,
    required this.title,
    this.enTag,
    this.count,
    this.leading,
    this.trailing,
    this.padding = EdgeInsets.zero,
    this.onTap,
  });

  final String title;
  final String? enTag;
  final int? count;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  static String inferEnTag(String title) {
    return switch (title) {
      '每日推荐' => 'DAILY',
      '刷歌推荐' => 'DISCOVER',
      '新歌速递' => 'NEW',
      '新碟上架' => 'ALBUMS',
      '我创建的歌单' => 'CREATED',
      '我收藏的歌单' => 'COLLECTED',
      '搜索历史' => 'HISTORY',
      '热门搜索' => 'TRENDING',
      '推荐歌单' => 'PLAYLISTS',
      '排行榜' => 'CHARTS',
      '未固定' => 'UNPINNED',
      '已固定' => 'PINNED',
      '推荐模式' => 'MODE',
      '推荐依据' => 'SOURCE',
      '即将播放' => 'UPCOMING',
      '快捷入口' => 'PORTAL',
      '会员与签到' => 'PRIVILEGE',
      _ => 'SECTION',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color gold = crystalGoldColor(context);
    final String tag = enTag ?? inferEnTag(title);

    final row = Padding(
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 6),
          ] else ...[
            CrystalDiamond(size: 6, color: cs.primary),
            const SizedBox(width: 9),
          ],
          if (tag.isNotEmpty)
            Text(
              '$tag // ',
              style: TextStyle(
                color: cs.primary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
              ),
            ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.75,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
              decoration: ShapeDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.42),
                shape: BeveledRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                  side: BorderSide(
                    color: gold.withValues(alpha: 0.45),
                    width: 0.7,
                  ),
                ),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: cs.primary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 0.7,
              color: gold.withValues(alpha: 0.36),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 6),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: row,
    );
  }
}

/// 绯晶雅韵切角双细线封面画框：
///
/// 复刻发现页 [CrystalDiscoverTrackRow] 的 1.2px 外框 + 香槟金/主色描边 + 内层切角裁切。
class CrystalArtworkFrame extends StatelessWidget {
  const CrystalArtworkFrame({
    super.key,
    required this.child,
    this.size,
    this.bevel = 5.0,
    this.active = false,
    this.borderColor,
    this.padding = 1.2,
  });

  final Widget child;
  final double? size;
  final double bevel;
  final bool active;
  final Color? borderColor;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color gold = crystalGoldColor(context);
    final Color effectiveBorder =
        borderColor ??
        (active ? cs.primary : gold).withValues(alpha: active ? 0.85 : 0.46);
    final double innerBevel = (bevel - 1.0).clamp(0.0, bevel);

    Widget content = ClipPath(
      clipper: ShapeBorderClipper(
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(innerBevel)),
        ),
      ),
      child: child,
    );

    if (size != null) {
      content = SizedBox(width: size, height: size, child: content);
    }

    return Container(
      padding: EdgeInsets.all(padding),
      decoration: ShapeDecoration(
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(bevel)),
          side: BorderSide(color: effectiveBorder, width: active ? 0.95 : 0.8),
        ),
      ),
      child: content,
    );
  }
}

/// 绯晶雅韵香槟金双环头像框（歌手 / 用户头像专用）。
class CrystalAvatarFrame extends StatelessWidget {
  const CrystalAvatarFrame({
    super.key,
    required this.child,
    this.active = false,
    this.padding = 2.0,
  });

  final Widget child;
  final bool active;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color gold = crystalGoldColor(context);
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: (active ? cs.primary : gold).withValues(
            alpha: active ? 0.82 : 0.50,
          ),
          width: 0.9,
        ),
      ),
      child: child,
    );
  }
}

/// 绯晶雅韵切角微透卡片容器（零重灰阴影，仅以雪花石膏/曜石浅底 + 香槟金细线勾勒）。
class CrystalBeveledCard extends StatelessWidget {
  const CrystalBeveledCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.bevel = 8.0,
    this.active = false,
    this.padding,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double bevel;
  final bool active;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color gold = crystalGoldColor(context);
    final shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(bevel)),
    );
    final Color fill = color ?? crystalCardSurface(context, emphasized: active);
    final Color stroke =
        borderColor ??
        (active ? cs.primary : gold).withValues(alpha: active ? 0.78 : 0.38);

    Widget body = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    if (onTap != null || onLongPress != null) {
      body = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: shape,
        child: body,
      );
    }

    return Material(
      color: fill,
      surfaceTintColor: Colors.transparent,
      shape: shape.copyWith(
        side: BorderSide(color: stroke, width: active ? 1.05 : 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }
}

/// 绯晶雅韵「单列 / 双列」切换按钮：
///
/// - 绯晶模式：切角香槟金细线徽章，宽屏附 `单列`/`双列` 精致文案，窄屏自适应精简；
/// - 经典模式：回落简洁图标按钮，视觉不突兀。
class CrystalColumnToggleButton extends StatelessWidget {
  const CrystalColumnToggleButton({
    super.key,
    required this.twoColumn,
    required this.onToggle,
    this.showLabel = true,
  });

  final bool twoColumn;
  final VoidCallback onToggle;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bool crystal = isCrystalUi(context);
    final String tooltip = twoColumn ? '切换为单列显示' : '切换为双列显示';
    final IconData icon = twoColumn
        ? Icons.view_stream_outlined
        : Icons.grid_view_outlined;

    if (!crystal) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 21),
        onPressed: () {
          AppHaptics.lightImpact(HapticCategory.control);
          onToggle();
        },
      );
    }

    final Color gold = crystalGoldColor(context);
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    final bool compact = !showLabel || MediaQuery.sizeOf(context).width < 420;
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
    );

    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          AppHaptics.lightImpact(HapticCategory.control);
          onToggle();
        },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: 5,
          ),
          decoration: ShapeDecoration(
            color: twoColumn
                ? cs.primaryContainer.withValues(alpha: isLight ? 0.56 : 0.44)
                : cs.onSurface.withValues(alpha: isLight ? 0.045 : 0.08),
            shape: shape.copyWith(
              side: BorderSide(
                color: twoColumn
                    ? cs.primary.withValues(alpha: 0.72)
                    : gold.withValues(alpha: 0.42),
                width: 0.8,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ColumnGlyph(
                twoColumn: twoColumn,
                color: twoColumn ? cs.primary : cs.onSurfaceVariant,
              ),
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(
                  twoColumn ? '双列' : '单列',
                  style: TextStyle(
                    color: twoColumn ? cs.primary : cs.onSurface,
                    fontSize: 11.5,
                    fontWeight: twoColumn ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 几何极简单列/双列小图标（自绘 14×14，清晰直观、与绯晶细线风格严丝合缝）。
class _ColumnGlyph extends StatelessWidget {
  const _ColumnGlyph({required this.twoColumn, required this.color});

  final bool twoColumn;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: CustomPaint(
        painter: _ColumnGlyphPainter(twoColumn: twoColumn, color: color),
      ),
    );
  }
}

class _ColumnGlyphPainter extends CustomPainter {
  const _ColumnGlyphPainter({required this.twoColumn, required this.color});

  final bool twoColumn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    if (twoColumn) {
      const double gap = 2.4;
      final double colW = (size.width - gap - 1.2) / 2;
      final double rowH = (size.height - gap - 1.2) / 2;
      canvas.drawRect(Rect.fromLTWH(0.6, 0.6, colW, rowH), paint);
      canvas.drawRect(
        Rect.fromLTWH(0.6 + colW + gap, 0.6, colW, rowH),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(0.6, 0.6 + rowH + gap, colW, rowH),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(0.6 + colW + gap, 0.6 + rowH + gap, colW, rowH),
        paint,
      );
    } else {
      final double w = size.width - 1.2;
      canvas.drawRect(Rect.fromLTWH(0.6, 1.2, w, 4.4), paint);
      canvas.drawRect(Rect.fromLTWH(0.6, 8.2, w, 4.4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ColumnGlyphPainter oldDelegate) =>
      oldDelegate.twoColumn != twoColumn || oldDelegate.color != color;
}

/// 绯晶雅韵切角搜索框外壳：替代圆润厚重灰胶囊，呈现雪花石膏/曜石切角 + 香槟金细线。
class CrystalSearchFieldShell extends StatelessWidget {
  const CrystalSearchFieldShell({
    super.key,
    required this.child,
    this.focused = false,
    this.height = 44,
  });

  final Widget child;
  final bool focused;
  final double height;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    final Color gold = crystalGoldColor(context);
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
    );

    return Container(
      height: height,
      decoration: ShapeDecoration(
        color: cs.surfaceContainerLowest.withValues(
          alpha: isLight ? 0.94 : 0.88,
        ),
        shape: shape.copyWith(
          side: BorderSide(
            color: focused
                ? cs.primary.withValues(alpha: 0.76)
                : gold.withValues(alpha: 0.44),
            width: focused ? 1.05 : 0.85,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// 绯晶雅韵香槟金极细分隔线（0.7px）。
class CrystalHairlineDivider extends StatelessWidget {
  const CrystalHairlineDivider({
    super.key,
    this.alpha = 0.34,
    this.margin = EdgeInsets.zero,
  });

  final double alpha;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.7,
      margin: margin,
      color: crystalGoldColor(context).withValues(alpha: alpha),
    );
  }
}

/// 绯晶雅韵切角小型标签 / 芯片（搜索历史、热搜榜切换、过滤词条等）。
class CrystalTagChip extends StatelessWidget {
  const CrystalTagChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color gold = crystalGoldColor(context);
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
    );

    return Material(
      color: selected
          ? cs.primaryContainer.withValues(alpha: isLight ? 0.72 : 0.56)
          : cs.surfaceContainerLowest.withValues(alpha: isLight ? 0.90 : 0.82),
      surfaceTintColor: Colors.transparent,
      shape: shape.copyWith(
        side: BorderSide(
          color: selected
              ? cs.primary.withValues(alpha: 0.78)
              : gold.withValues(alpha: 0.36),
          width: selected ? 0.95 : 0.75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: shape,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 6),
              ] else if (selected) ...[
                CrystalDiamond(size: 4.5, color: cs.primary),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? cs.primary : cs.onSurface,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  letterSpacing: 0.55,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 绯晶雅韵 TabBar 装饰容器：为标准 [TabBar] 补上一致的雪花石膏/曜石浅透底与香槟金底线。
class CrystalTabBarFrame extends StatelessWidget {
  const CrystalTabBarFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    final Color gold = crystalGoldColor(context);
    return Container(
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: isLight ? 0.72 : 0.68),
        border: Border(
          bottom: BorderSide(color: gold.withValues(alpha: 0.32), width: 0.75),
        ),
      ),
      child: child,
    );
  }
}
