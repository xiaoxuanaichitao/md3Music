import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/crystal_ui_theme.dart';
import '../../core/utils/app_haptics.dart';
import '../../core/widgets/crystal_ui_elements.dart';
import '../../data/models/song.dart';
import '../../providers/player_provider.dart';
import '../../providers/tab_config_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/smart_artwork_image.dart';
import '../player/full_player_route.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';

/// 绯晶雅韵导航项视觉元信息（英中双语编辑排版 + 轮廓/实心图标）。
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

/// 根据 [TabItem] 生成对应的绯晶导航元信息，自动覆盖「主页管理」里的全部官方与可选功能页。
CrystalNavTab crystalNavTabFor(TabItem item) {
  return switch (item.id) {
    'discover' => CrystalNavTab(
      id: item.id,
      enLabel: 'DISCOVER',
      zhLabel: item.label,
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
    ),
    'favorites' => CrystalNavTab(
      id: item.id,
      enLabel: 'ARCHIVE',
      zhLabel: item.label,
      icon: Icons.favorite_border_rounded,
      activeIcon: Icons.favorite_rounded,
    ),
    'launchpad' => CrystalNavTab(
      id: item.id,
      enLabel: 'LAUNCH',
      zhLabel: item.label,
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view,
    ),
    'library' => CrystalNavTab(
      id: item.id,
      enLabel: 'LIBRARY',
      zhLabel: item.label,
      icon: Icons.library_music_outlined,
      activeIcon: Icons.library_music_rounded,
    ),
    'user' => CrystalNavTab(
      id: item.id,
      enLabel: 'PROFILE',
      zhLabel: item.label,
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
    'fm' => CrystalNavTab(
      id: item.id,
      enLabel: 'FM',
      zhLabel: item.label,
      icon: Icons.radio_outlined,
      activeIcon: Icons.radio,
    ),
    'coverflow' => CrystalNavTab(
      id: item.id,
      enLabel: 'COVERFLOW',
      zhLabel: item.label,
      icon: Icons.album_outlined,
      activeIcon: Icons.album,
    ),
    'search' => CrystalNavTab(
      id: item.id,
      enLabel: 'SEARCH',
      zhLabel: item.label,
      icon: Icons.search_rounded,
      activeIcon: Icons.search_rounded,
    ),
    'charts' => CrystalNavTab(
      id: item.id,
      enLabel: 'CHARTS',
      zhLabel: item.label,
      icon: Icons.leaderboard_outlined,
      activeIcon: Icons.leaderboard,
    ),
    'ip' => CrystalNavTab(
      id: item.id,
      enLabel: 'CURATED',
      zhLabel: item.label,
      icon: Icons.edit_note_outlined,
      activeIcon: Icons.edit_note,
    ),
    'recognition' => CrystalNavTab(
      id: item.id,
      enLabel: 'SHAZAM',
      zhLabel: item.label,
      icon: Icons.mic_none_rounded,
      activeIcon: Icons.mic_rounded,
    ),
    'audiobook' => CrystalNavTab(
      id: item.id,
      enLabel: 'AUDIOBOOK',
      zhLabel: item.label,
      icon: Icons.auto_stories_outlined,
      activeIcon: Icons.auto_stories,
    ),
    'scene' => CrystalNavTab(
      id: item.id,
      enLabel: 'SCENE',
      zhLabel: item.label,
      icon: Icons.landscape_outlined,
      activeIcon: Icons.landscape,
    ),
    'channel' => CrystalNavTab(
      id: item.id,
      enLabel: 'CHANNEL',
      zhLabel: item.label,
      icon: Icons.podcasts_outlined,
      activeIcon: Icons.podcasts,
    ),
    'sheet' => CrystalNavTab(
      id: item.id,
      enLabel: 'SHEET',
      zhLabel: item.label,
      icon: Icons.queue_music_outlined,
      activeIcon: Icons.queue_music,
    ),
    'brush' => CrystalNavTab(
      id: item.id,
      enLabel: 'FEED',
      zhLabel: item.label,
      icon: Icons.swipe_outlined,
      activeIcon: Icons.swipe,
    ),
    'listen_together' => CrystalNavTab(
      id: item.id,
      enLabel: 'TOGETHER',
      zhLabel: item.label,
      icon: Icons.groups_outlined,
      activeIcon: Icons.groups,
    ),
    'settings' => CrystalNavTab(
      id: item.id,
      enLabel: 'SETTINGS',
      zhLabel: item.label,
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings,
    ),
    _ => CrystalNavTab(
      id: item.id,
      enLabel: item.id.toUpperCase(),
      zhLabel: item.label,
      icon: Icons.circle_outlined,
      activeIcon: Icons.circle,
    ),
  };
}

/// 「绯晶雅韵 UI」专属主壳层（完整同步「主页管理」动态标签开关与排序）：
///
/// - 手机竖屏：全幅星轨晶屑画布 + 切角迷你播控条 + 零灰框绯红菱形底栏（超过 5 项自动平滑横滑）；
/// - 平板 / Windows 宽屏：左侧可滚动 `•─── EN 中文` 引导线侧栏 + 右侧内容画布 + 底部绯晶播控条。
class CrystalAppShell extends StatefulWidget {
  const CrystalAppShell({
    super.key,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.pageBuilder,
    required this.onDestinationSelected,
  });

  final List<TabItem> visibleTabs;
  final int selectedIndex;
  final Widget Function(String tabId) pageBuilder;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<CrystalAppShell> createState() => CrystalAppShellState();
}

class CrystalAppShellState extends State<CrystalAppShell> {
  /// 按 tabId 懒加载缓存已访问的页面，避免冷启动一次性挂载全部可选页。
  final Map<String, Widget> _pageCache = <String, Widget>{};

  int get _safeSelectedIndex {
    if (widget.visibleTabs.isEmpty) return 0;
    return widget.selectedIndex.clamp(0, widget.visibleTabs.length - 1);
  }

  /// 返回键优先回到首个标签页。
  bool handleBackPressed() {
    if (_safeSelectedIndex != 0) {
      widget.onDestinationSelected(0);
      return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant CrystalAppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final activeIds = {for (final t in widget.visibleTabs) t.id};
    _pageCache.removeWhere((id, _) => !activeIds.contains(id));
  }

  void _selectIndex(int index) {
    if (index < 0 || index >= widget.visibleTabs.length) return;
    if (index == _safeSelectedIndex) return;
    AppHaptics.lightImpact(HapticCategory.navigation);
    widget.onDestinationSelected(index);
  }

  void _openSearch() {
    final searchIdx = widget.visibleTabs.indexWhere((t) => t.id == 'search');
    if (searchIdx >= 0) {
      _selectIndex(searchIdx);
      return;
    }
    AppHaptics.lightImpact(HapticCategory.navigation);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SearchPage()),
    );
  }

  void _openSettings() {
    final settingsIdx = widget.visibleTabs.indexWhere(
      (t) => t.id == 'settings',
    );
    if (settingsIdx >= 0) {
      _selectIndex(settingsIdx);
      return;
    }
    AppHaptics.lightImpact(HapticCategory.navigation);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.visibleTabs;
    if (tabs.isEmpty) return const SizedBox.shrink();

    final int currentIndex = _safeSelectedIndex;
    final String activeId = tabs[currentIndex].id;
    _pageCache.putIfAbsent(activeId, () => widget.pageBuilder(activeId));

    final navTabs = [for (final item in tabs) crystalNavTabFor(item)];
    final bool isWide = MediaQuery.sizeOf(context).width >= 720;

    final Widget mainContent = IndexedStack(
      index: currentIndex,
      children: [
        for (final item in tabs)
          KeyedSubtree(
            key: ValueKey('crystal_tab_${item.id}'),
            child: _pageCache[item.id] ?? const SizedBox.shrink(),
          ),
      ],
    );

    if (isWide) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Row(
            children: [
              _CrystalSideRail(
                tabs: navTabs,
                selectedIndex: currentIndex,
                onSelect: _selectIndex,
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
            tabs: navTabs,
            selectedIndex: currentIndex,
            onSelect: _selectIndex,
          ),
        ],
      ),
    );
  }
}

/// 竖屏零灰框绯晶底栏：
/// - `<= 5` 项时等宽排布；
/// - `> 5` 项（用户在主页管理开启更多功能）时自动变为流畅横向滚动栏，标签与菱形永不挤压溢出。
class _CrystalBottomNavBar extends StatelessWidget {
  const _CrystalBottomNavBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<CrystalNavTab> tabs;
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
    final bool scrollable = tabs.length > 5;

    Widget buildItem(int i) => _CrystalBottomNavItem(
      tab: tabs[i],
      selected: i == selectedIndex,
      isLight: isLight,
      primary: cs.primary,
      gold: gold,
      muted: cs.onSurfaceVariant,
      onTap: () => onSelect(i),
    );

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
        child: scrollable
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    for (int i = 0; i < tabs.length; i++)
                      SizedBox(width: 74, child: buildItem(i)),
                  ],
                ),
              )
            : Row(
                children: [
                  for (int i = 0; i < tabs.length; i++)
                    Expanded(child: buildItem(i)),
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
              width: 56,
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
                        width: 56,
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                widget.tab.zhLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  letterSpacing: widget.selected ? 1.0 : 0.4,
                  color: widget.selected ? widget.primary : widget.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 宽屏 / 平板 / Windows 左侧均衡对齐 `•─── EN 中文` 引导线导航侧栏：
///
/// - 固定左列引导线槽位 + 固定宽英文列 + 对齐中文列，选中与未选中三列严丝合缝；
/// - 纵向按可用高度均匀舒展分布（不留大片空白），项数超出时自动平滑滚动；
/// - 底部保留 `SEARCH 检索曲目` + `SETTINGS 系统设置` 以及 `ALABASTER / OBSIDIAN` 昼夜切换入口。
class _CrystalSideRail extends StatelessWidget {
  const _CrystalSideRail({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelect,
    required this.onOpenSearch,
    required this.onOpenSettings,
  });

  final List<CrystalNavTab> tabs;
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
    final themeProvider = context.watch<ThemeProvider?>();

    return Container(
      width: 244,
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: isLight ? 0.90 : 0.88),
        border: Border(
          right: BorderSide(color: gold.withValues(alpha: 0.34), width: 0.85),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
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
          const SizedBox(height: 16),
          Container(
            height: 0.7,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: gold.withValues(alpha: 0.32),
          ),
          // 动态导航列表：项数适配高度时均匀撑开，消除中部大片空白；超出高度时平滑滚动
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                const double minRowHeight = 40.0;
                final double needed = tabs.length * minRowHeight + 16;
                final bool fits = needed <= box.maxHeight && tabs.isNotEmpty;
                if (fits) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < tabs.length; i++)
                          _CrystalRailMenuItem(
                            enLabel: tabs[i].enLabel,
                            zhLabel: tabs[i].zhLabel,
                            selected: i == selectedIndex,
                            primary: cs.primary,
                            ink: cs.onSurface,
                            muted: cs.onSurfaceVariant,
                            onTap: () => onSelect(i),
                          ),
                      ],
                    ),
                  );
                }
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < tabs.length; i++)
                        _CrystalRailMenuItem(
                          enLabel: tabs[i].enLabel,
                          zhLabel: tabs[i].zhLabel,
                          selected: i == selectedIndex,
                          primary: cs.primary,
                          ink: cs.onSurface,
                          muted: cs.onSurfaceVariant,
                          onTap: () => onSelect(i),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            height: 0.7,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: gold.withValues(alpha: 0.28),
          ),
          const SizedBox(height: 8),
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
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              AppHaptics.lightImpact(HapticCategory.control);
              themeProvider?.setThemeMode(
                isLight ? ThemeMode.dark : ThemeMode.light,
              );
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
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
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isLight
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      size: 16,
                      color: gold,
                    ),
                  ),
                ],
              ),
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
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Row(
          children: [
            // 固定 28dp 引导线槽位：选中时线加长变红但不挤压右侧文字，确保整列垂直对齐
            SizedBox(
              width: 28,
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: selected ? 4.8 : 3.2,
                    height: selected ? 4.8 : 3.2,
                    decoration: BoxDecoration(
                      color: selected ? primary : muted.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: selected ? 17 : 10,
                    height: selected ? 1.15 : 0.75,
                    color: (selected ? primary : muted).withValues(
                      alpha: selected ? 0.92 : 0.42,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 固定 84dp 英文标签列，保证中英文两列整齐成线
            SizedBox(
              width: 84,
              child: Text(
                enLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? primary : ink,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                zhLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: selected ? primary.withValues(alpha: 0.90) : muted,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                  letterSpacing: 0.6,
                ),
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
