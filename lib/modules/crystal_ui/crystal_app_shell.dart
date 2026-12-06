import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/widgets/crystal_ui_elements.dart';
import '../../data/models/song.dart';
import '../../providers/player_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/smart_artwork_image.dart';
import '../discover/discover_page.dart';
import '../library/library_page.dart';
import '../player/full_player_route.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';
import '../user/favorites_page.dart';
import '../user/user_center_page.dart';
import 'crystal_home_page.dart';

/// 绯晶雅韵主导航项定义（英中双语编辑排版）。
class CrystalNavTab {
  final String id;
  final String enLabel;
  final String zhLabel;
  final IconData icon;
  final IconData activeIcon;

  const CrystalNavTab({
    required this.id,
    required this.enLabel,
    required this.zhLabel,
    required this.icon,
    required this.activeIcon,
  });
}

const List<CrystalNavTab> kCrystalNavTabs = [
  CrystalNavTab(
    id: 'hub',
    enLabel: 'SANCTUM',
    zhLabel: '殿堂',
    icon: Icons.diamond_outlined,
    activeIcon: Icons.diamond_rounded,
  ),
  CrystalNavTab(
    id: 'discover',
    enLabel: 'DISCOVER',
    zhLabel: '发现',
    icon: Icons.explore_outlined,
    activeIcon: Icons.explore_rounded,
  ),
  CrystalNavTab(
    id: 'favorites',
    enLabel: 'ARCHIVE',
    zhLabel: '收藏',
    icon: Icons.favorite_border_rounded,
    activeIcon: Icons.favorite_rounded,
  ),
  CrystalNavTab(
    id: 'library',
    enLabel: 'LIBRARY',
    zhLabel: '曲库',
    icon: Icons.library_music_outlined,
    activeIcon: Icons.library_music_rounded,
  ),
  CrystalNavTab(
    id: 'user',
    enLabel: 'PROFILE',
    zhLabel: '我的',
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
  ),
];

/// 「绯晶雅韵 UI」完全重构的专属主壳层。
///
/// 彻底替换默认 Material NavigationBar 与常规底栏结构：
/// - 竖屏：全幅星轨晶屑画布 + 切角迷你播控条 + 零灰框绯红切面菱形底栏；
/// - 宽屏 / Windows：左侧 `•───` 引导线高雅导航侧栏 + 右侧沉浸画布 + 底部绯晶播控条。
class CrystalAppShell extends StatefulWidget {
  const CrystalAppShell({super.key});

  @override
  State<CrystalAppShell> createState() => CrystalAppShellState();
}

class CrystalAppShellState extends State<CrystalAppShell> {
  int _selectedIndex = 0;

  /// 供外部或返回键逻辑切回殿堂首页。
  bool handleBackPressed() {
    if (_selectedIndex != 0) {
      setState(() => _selectedIndex = 0);
      return true;
    }
    return false;
  }

  void switchToTabIndex(int index) {
    if (index < 0 || index >= kCrystalNavTabs.length) return;
    if (_selectedIndex == index) return;
    AppHaptics.lightImpact(HapticCategory.navigation);
    setState(() => _selectedIndex = index);
  }

  void _openSearch() {
    AppHaptics.lightImpact(HapticCategory.navigation);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SearchPage()),
    );
  }

  void _openSettings() {
    AppHaptics.lightImpact(HapticCategory.navigation);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 780;
    final List<Widget> pages = [
      CrystalHomePage(
        onSwitchTab: switchToTabIndex,
        onOpenSearch: _openSearch,
        onOpenSettings: _openSettings,
      ),
      const DiscoverPage(),
      const FavoritesPage(),
      const LibraryPage(),
      const UserCenterPage(),
    ];

    final Widget mainContent = IndexedStack(
      index: _selectedIndex,
      children: pages,
    );

    if (isWide) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Row(
            children: [
              _CrystalSideRail(
                selectedIndex: _selectedIndex,
                onSelect: switchToTabIndex,
                onOpenSearch: _openSearch,
                onOpenSettings: _openSettings,
              ),
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: mainContent),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: CrystalMiniPlayer(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Expanded(child: mainContent),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: CrystalMiniPlayer(),
          ),
          _CrystalBottomNavBar(
            selectedIndex: _selectedIndex,
            onSelect: switchToTabIndex,
          ),
        ],
      ),
    );
  }
}

/// 竖屏零灰框绯晶底栏：完全自绘触摸交互，绝不出现 Material 默认灰色圆角反馈框。
class _CrystalBottomNavBar extends StatelessWidget {
  const _CrystalBottomNavBar({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: isLight ? 0.94 : 0.92),
        border: Border(
          top: BorderSide(
            color: gold.withValues(alpha: 0.38),
            width: 0.85,
          ),
        ),
      ),
      child: SizedBox(
        height: 60,
        child: Row(
          children: [
            for (int i = 0; i < kCrystalNavTabs.length; i++)
              Expanded(
                child: _CrystalBottomNavItem(
                  tab: kCrystalNavTabs[i],
                  selected: i == selectedIndex,
                  isLight: isLight,
                  primary: cs.primary,
                  gold: gold,
                  muted: cs.onSurfaceVariant,
                  onTap: () => onSelect(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CrystalBottomNavItem extends StatefulWidget {
  const _CrystalBottomNavItem({
    required this.tab,
    required this.selected,
    required this.isLight,
    required this.primary,
    required this.gold,
    required this.muted,
    required this.onTap,
  });

  final CrystalNavTab tab;
  final bool selected;
  final bool isLight;
  final Color primary;
  final Color gold;
  final Color muted;
  final VoidCallback onTap;

  @override
  State<_CrystalBottomNavItem> createState() => _CrystalBottomNavItemState();
}

class _CrystalBottomNavItemState extends State<_CrystalBottomNavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 58,
              height: 30,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedScale(
                    scale: widget.selected ? 1.0 : 0.45,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: AnimatedOpacity(
                      opacity: widget.selected ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 160),
                      child: SizedBox(
                        width: 58,
                        height: 30,
                        child: CustomPaint(
                          painter: CrystalNavDiamondPainter(
                            isLight: widget.isLight,
                            primary: widget.primary,
                            gold: widget.gold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    widget.selected ? widget.tab.activeIcon : widget.tab.icon,
                    size: widget.selected ? 19 : 21,
                    color: widget.selected ? Colors.white : widget.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.tab.zhLabel,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
                letterSpacing: widget.selected ? 1.4 : 0.6,
                color: widget.selected ? widget.primary : widget.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 宽屏 / Windows 左侧 `•───` 引导线导航侧栏（高度致敬参考图右侧菜单美学）。
class _CrystalSideRail extends StatelessWidget {
  const _CrystalSideRail({
    required this.selectedIndex,
    required this.onSelect,
    required this.onOpenSearch,
    required this.onOpenSettings,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;
    final themeProvider = context.watch<ThemeProvider>();

    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: isLight ? 0.90 : 0.88),
        border: Border(
          right: BorderSide(color: gold.withValues(alpha: 0.34), width: 0.85),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          // 顶部晶簇徽章 + TIANLE 标识
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                CrystalClusterEmblem(isLight: isLight, size: 42),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TIANLE',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 3.0,
                      ),
                    ),
                    Text(
                      '绯晶雅韵 // UI',
                      style: TextStyle(
                        color: cs.primary,
                        fontSize: 10,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Container(
            height: 0.7,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: gold.withValues(alpha: 0.32),
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < kCrystalNavTabs.length; i++)
            _CrystalRailMenuItem(
              enLabel: kCrystalNavTabs[i].enLabel,
              zhLabel: kCrystalNavTabs[i].zhLabel,
              selected: i == selectedIndex,
              primary: cs.primary,
              ink: cs.onSurface,
              muted: cs.onSurfaceVariant,
              onTap: () => onSelect(i),
            ),
          const Spacer(),
          Container(
            height: 0.7,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: gold.withValues(alpha: 0.28),
          ),
          const SizedBox(height: 10),
          _CrystalRailMenuItem(
            enLabel: 'SEARCH',
            zhLabel: '检索曲目',
            selected: false,
            primary: cs.primary,
            ink: cs.onSurface,
            muted: cs.onSurfaceVariant,
            onTap: onOpenSearch,
          ),
          _CrystalRailMenuItem(
            enLabel: 'SETTINGS',
            zhLabel: '系统设置',
            selected: false,
            primary: cs.primary,
            ink: cs.onSurface,
            muted: cs.onSurfaceVariant,
            onTap: onOpenSettings,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isLight ? 'ALABASTER' : 'OBSIDIAN',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 9.5,
                    letterSpacing: 1.5,
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    themeProvider.setThemeMode(
                      isLight ? ThemeMode.dark : ThemeMode.light,
                    );
                  },
                  child: Icon(
                    isLight ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                    size: 16,
                    color: gold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CrystalRailMenuItem extends StatelessWidget {
  const _CrystalRailMenuItem({
    required this.enLabel,
    required this.zhLabel,
    required this.selected,
    required this.primary,
    required this.ink,
    required this.muted,
    required this.onTap,
  });

  final String enLabel;
  final String zhLabel;
  final bool selected;
  final Color primary;
  final Color ink;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: selected ? 5 : 3.5,
              height: selected ? 5 : 3.5,
              decoration: BoxDecoration(
                color: selected ? primary : muted.withValues(alpha: 0.7),
                shape: BoxShape.circle,
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: selected ? 26 : 14,
              height: selected ? 1.1 : 0.75,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: (selected ? primary : muted).withValues(
                alpha: selected ? 0.9 : 0.45,
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    enLabel,
                    style: TextStyle(
                      color: selected ? primary : ink,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      letterSpacing: 1.8,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      zhLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected
                            ? primary.withValues(alpha: 0.85)
                            : muted,
                        fontSize: 10.5,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 绯晶雅韵专属悬浮切角迷你播控条（零灰框交互 + 切面绯红菱形播放键 + 顶部极细进度线）。
class CrystalMiniPlayer extends StatelessWidget {
  const CrystalMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final Song? song = player.currentSong;
    if (song == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final Color gold = isLight
        ? CrystalPalette.lightGold
        : CrystalPalette.darkGold;

    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(9)),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AppHaptics.lightImpact(HapticCategory.navigation);
        openFullPlayer(context);
      },
      child: Container(
        decoration: ShapeDecoration(
          color: cs.surfaceContainerLowest.withValues(alpha: isLight ? 0.95 : 0.92),
          shape: shape.copyWith(
            side: BorderSide(color: gold.withValues(alpha: 0.48), width: 0.9),
          ),
        ),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: shape),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 顶部 1.8px 绯红细线进度条（仅订阅 positionNotifier，不触发整条重建）
              ValueListenableBuilder<Duration>(
                valueListenable: player.positionNotifier,
                builder: (context, pos, _) {
                  final totalMs =
                      player.duration?.inMilliseconds ??
                      song.duration.inMilliseconds;
                  final double ratio = totalMs > 0
                      ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                      : 0.0;
                  return SizedBox(
                    height: 2,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Container(
                          color: cs.outlineVariant.withValues(alpha: 0.35),
                        ),
                        FractionallySizedBox(
                          widthFactor: ratio,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [cs.primary, gold],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                child: Row(
                  children: [
                    // 切角双细线封面框
                    Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: ShapeDecoration(
                        shape: BeveledRectangleBorder(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(5),
                          ),
                          side: BorderSide(
                            color: gold.withValues(alpha: 0.55),
                            width: 0.8,
                          ),
                        ),
                      ),
                      child: ClipPath(
                        clipper: const ShapeBorderClipper(
                          shape: BeveledRectangleBorder(
                            borderRadius: BorderRadius.all(Radius.circular(4)),
                          ),
                        ),
                        child: SmartArtworkImage(
                          artworkUri: song.artworkUri,
                          fallbackFilePath: song.localPath,
                          songId: song.id,
                          size: 38,
                          borderRadius: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Text(
                                'BGM // ',
                                style: TextStyle(
                                  color: cs.primary,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  song.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            song.artist.isEmpty ? '未知歌手' : song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 11,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 切面绯红菱形播放/暂停键（无灰框）
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        AppHaptics.lightImpact(HapticCategory.control);
                        if (player.isPlaying) {
                          player.pause();
                        } else {
                          player.resume();
                        }
                      },
                      child: SizedBox(
                        width: 44,
                        height: 30,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: CrystalNavDiamondPainter(
                                  isLight: isLight,
                                  primary: cs.primary,
                                  gold: gold,
                                ),
                              ),
                            ),
                            Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        AppHaptics.lightImpact(HapticCategory.control);
                        player.next();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.skip_next_rounded,
                          size: 22,
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
