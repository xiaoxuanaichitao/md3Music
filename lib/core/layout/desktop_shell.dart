import 'dart:async';
import 'dart:io' show Platform;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../widgets/studio_motion/studio_glass.dart';
import '../../widgets/studio_motion/studio_yesplay_desktop_chrome.dart';
import '../../data/repositories/favorite_lists_cache.dart';
import '../../data/repositories/settings_repository.dart';
import '../../modules/login/login_page.dart';
import '../../modules/player/now_playing_bar.dart';
import '../../modules/playlist/playlist_page.dart';
import '../../modules/search/search_page.dart';
import '../../modules/settings/settings_page.dart';
import '../../modules/user/user_center_page.dart';
import '../../providers/kugou_provider.dart';
import '../../providers/tab_config_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import '../../services/kugou_api/kugou_models.dart';
import '../../widgets/resizable_splitter.dart';
import '../../widgets/smart_artwork_image.dart';
import '../platform_capabilities.dart' show isWindowsDesktop;
import '../services/windows_fullscreen.dart';
import '../services/windows_window_controls.dart';
import '../utils/app_text_context_menu.dart';
import '../widgets/desktop_input_layer.dart';
import '../widgets/windows_caption_buttons.dart';
import '../widgets/windows_window_frame.dart';
import 'adaptive_navigator.dart';
import 'page_layout.dart';

/// 现代桌面音乐播放器外壳（天乐电脑版默认外壳）。
///
/// 结构：
/// ```
/// Column [
///   一体化顶部工作栏（品牌/侧栏折叠 + 后退/前进 + 全局搜索 + 拖动区 + 主题/设置/全屏/三键）,
///   (可选) header 提示条,
///   Expanded( Row [ 现代左侧栏（主导航 + 我的歌单 + 底部账号）, 分隔条, Expanded(内容区) ] ),
///   NowPlayingBar（全宽底部播放栏：封面/信息/收藏 + 播控/进度 + 词/音量/队列/全屏）
/// ]
/// ```
class DesktopShell extends StatefulWidget {
  const DesktopShell({
    super.key,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.pageBuilder,
    required this.railDestinations,
    this.header,
  });

  final List<TabItem> visibleTabs;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// 由 tabId 构建该 Tab 的根页面（复用 `_MainLayout._buildPageForTab`）。
  final Widget Function(String tabId) pageBuilder;

  /// 复用主布局的 rail 目标（图标 + 文字），侧栏据此渲染。
  final List<NavigationRailDestination> railDestinations;

  /// 顶部横幅（如本地服务器未启动提示），置于顶栏之下。
  final Widget? header;

  @override
  State<DesktopShell> createState() => DesktopShellState();
}

class DesktopShellState extends State<DesktopShell> {
  static const double _kMinSidebar = 196.0;
  static const double _kMaxSidebar = 340.0;
  static const double _kDefaultSidebar = 236.0;
  static const double _kCollapsedSidebar = 70.0;
  static const double _kTopBarHeight = 48.0;

  static final Set<String> _kTwoPaneTabs = kTwoPaneTabs.intersection({
    'library',
    'favorites',
  });

  final SettingsRepository _settings = SettingsRepository();

  /// 每个 Tab 的中央内容 Navigator（按 tabId 保存，跨 Tab 重排也稳定）。
  final Map<String, GlobalKey<NavigatorState>> _navKeys = {};

  /// 每个 Tab 内容栈自己的框架 Hero 控制器（与 [_navKeys] 一一对应）。
  final Map<String, HeroController> _tabHeroControllers = {};

  /// 双栏 Tab 的右侧详情面板 Navigator（按 tabId 保存），供返回键驱动。
  final Map<String, GlobalKey<NavigatorState>> _detailKeys = {};

  /// 每个 Tab 中央栈的前进历史（所有 Tab 均支持前进/后退）。
  final Map<String, ForwardHistory> _navForwardHistories = {};

  /// 双栏 Tab 详情面板的前进历史（按 tabId 保存），供顶栏「前进」。
  final Map<String, ForwardHistory> _detailForwardHistories = {};

  /// 已访问过的 Tab（首次访问才构建其 Navigator，之后 IndexedStack 保活）。
  final Set<String> _visited = {};

  /// 顶栏全局搜索框焦点与控制器。
  final FocusNode _searchFocusNode = FocusNode();
  final TextEditingController _searchController = TextEditingController();
  late final VoidCallback _searchFocusCallback;

  double _sidebarWidth = _kDefaultSidebar;
  bool _sidebarCollapsed = false;
  int _sidebarWidthLoadVersion = 0;

  /// 侧栏快捷「我的歌单」列表（从缓存快速呈现，登录态变化后静默刷新）。
  List<KugouPlaylistBrief> _sidebarPlaylists = const [];
  bool _loadingPlaylists = false;
  bool? _lastLoggedInState;

  @override
  void initState() {
    super.initState();
    _markVisited();
    _searchFocusCallback = _focusGlobalSearch;
    DesktopInputRouter.searchFocusHandler = _searchFocusCallback;
    if (Platform.isWindows) {
      SettingsRepository.windowsSettingsResetRevision.addListener(
        _onWindowsSettingsReset,
      );
    }
    if (isWindowsDesktop) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          WindowsWindowFrame.integratedTitleBarActive.value = true;
        }
      });
    }
    _loadSidebarWidth();
    unawaited(_loadSidebarPlaylists(fromNetwork: false));
  }

  @override
  void dispose() {
    if (identical(DesktopInputRouter.searchFocusHandler, _searchFocusCallback)) {
      DesktopInputRouter.searchFocusHandler = null;
    }
    if (isWindowsDesktop) {
      WindowsWindowFrame.integratedTitleBarActive.value = false;
    }
    if (Platform.isWindows) {
      SettingsRepository.windowsSettingsResetRevision.removeListener(
        _onWindowsSettingsReset,
      );
    }
    _searchFocusNode.dispose();
    _searchController.dispose();
    for (final controller in _tabHeroControllers.values) {
      controller.dispose();
    }
    _tabHeroControllers.clear();
    for (final h in _navForwardHistories.values) {
      h.dispose();
    }
    for (final h in _detailForwardHistories.values) {
      h.dispose();
    }
    super.dispose();
  }

  void _focusGlobalSearch() {
    if (!mounted) return;
    _searchFocusNode.requestFocus();
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _searchController.text.length,
    );
  }

  void _onWindowsSettingsReset() {
    _loadSidebarWidth(resetToDefaultWhenMissing: true);
  }

  Future<void> _loadSidebarWidth({
    bool resetToDefaultWhenMissing = false,
  }) async {
    final loadVersion = ++_sidebarWidthLoadVersion;
    final w = await _settings.getDesktopSidebarWidth();
    if (!mounted || loadVersion != _sidebarWidthLoadVersion) return;
    if (w == null && !resetToDefaultWhenMissing) return;
    setState(
      () => _sidebarWidth = (w ?? _kDefaultSidebar).clamp(
        _kMinSidebar,
        _kMaxSidebar,
      ),
    );
  }

  Future<void> _loadSidebarPlaylists({required bool fromNetwork}) async {
    if (_loadingPlaylists) return;
    if (!fromNetwork) {
      try {
        final cached = await FavoriteListsCache.readPlaylists();
        if (mounted && cached.isNotEmpty) {
          setState(() => _sidebarPlaylists = cached);
        }
      } catch (_) {}
      return;
    }

    setState(() => _loadingPlaylists = true);
    try {
      final resp = await KugouApiClient().getUserPlaylist(pagesize: 50);
      final data = resp?['data'];
      final info = data is Map ? data['info'] as List<dynamic>? : null;
      if (info != null) {
        final parsed = <KugouPlaylistBrief>[];
        for (final item in info) {
          if (item is Map<String, dynamic>) {
            final brief = KugouPlaylistBrief.fromJson(item);
            if (brief.source != 2) {
              parsed.add(brief);
            }
          }
        }
        if (parsed.isNotEmpty) {
          unawaited(FavoriteListsCache.savePlaylists(parsed));
          if (mounted) {
            setState(() => _sidebarPlaylists = parsed);
          }
        }
      }
    } catch (_) {
      // 网络失败时保留缓存列表，不打扰用户。
    } finally {
      if (mounted) {
        setState(() => _loadingPlaylists = false);
      }
    }
  }

  void _markVisited() {
    final idx = widget.selectedIndex;
    if (idx >= 0 && idx < widget.visibleTabs.length) {
      _visited.add(widget.visibleTabs[idx].id);
    }
  }

  @override
  void didUpdateWidget(covariant DesktopShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      final leaving = oldWidget.visibleTabs;
      if (oldWidget.selectedIndex >= 0 &&
          oldWidget.selectedIndex < leaving.length) {
        final leftId = leaving[oldWidget.selectedIndex].id;
        _resetTabStacksDeferred(leftId);
      }
      _markVisited();
    }
  }

  void _resetTabStacksDeferred(String tabId) {
    final navHist = _navForwardHistories[tabId];
    final detailHist = _detailForwardHistories[tabId];
    navHist?.suppressRecord = true;
    navHist?.invalidate();
    detailHist?.suppressRecord = true;
    detailHist?.invalidate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navKeys[tabId]?.currentState?.popUntil((r) => r.isFirst);
      _detailKeys[tabId]?.currentState?.popUntil((r) => r.isFirst);
      navHist?.suppressRecord = false;
      detailHist?.suppressRecord = false;
      _onNavChanged();
    });
  }

  void _handleSidebarTabTap(int index) {
    if (index == widget.selectedIndex) {
      // 再次点击当前选中的侧栏 Tab：平滑回到该 Tab 的根页面。
      final tabId = _currentTabId();
      if (tabId != null) {
        _resetTabStacksDeferred(tabId);
      }
      return;
    }
    widget.onDestinationSelected(index);
  }

  GlobalKey<NavigatorState> _navKey(String tabId) =>
      _navKeys.putIfAbsent(tabId, () => GlobalKey<NavigatorState>());

  GlobalKey<NavigatorState> _detailKey(String tabId) =>
      _detailKeys.putIfAbsent(tabId, () => GlobalKey<NavigatorState>());

  ForwardHistory _navForwardHistory(String tabId) =>
      _navForwardHistories.putIfAbsent(tabId, ForwardHistory.new);

  ForwardHistory _detailForwardHistory(String tabId) =>
      _detailForwardHistories.putIfAbsent(tabId, ForwardHistory.new);

  String? _currentTabId() {
    final idx = widget.selectedIndex;
    if (idx < 0 || idx >= widget.visibleTabs.length) return null;
    return widget.visibleTabs[idx].id;
  }

  /// 供根 [PopScope] 与顶栏后退按钮调用：优先回退详情面板栈，其次中央内容栈。
  Future<bool> maybePop() async {
    final tabId = _currentTabId();
    final detail = tabId == null ? null : _detailKeys[tabId]?.currentState;
    if (detail != null && await detail.maybePop()) {
      _onNavChanged();
      return true;
    }
    final nav = _activeNav();
    final popped = await nav?.maybePop() ?? false;
    if (popped) _onNavChanged();
    return popped;
  }

  bool _activeCanPop() {
    final tabId = _currentTabId();
    final detail = tabId == null ? null : _detailKeys[tabId]?.currentState;
    if (detail != null && detail.canPop()) return true;
    return _activeNav()?.canPop() ?? false;
  }

  bool _activeCanGoForward() {
    final tabId = _currentTabId();
    if (tabId == null) return false;
    if (_detailKeys[tabId]?.currentState != null && _kTwoPaneTabs.contains(tabId) &&
        (_detailForwardHistories[tabId]?.canGoForward ?? false)) {
      return true;
    }
    return _navForwardHistories[tabId]?.canGoForward ?? false;
  }

  /// 顶栏「前进」/ 鼠标侧键前进 / Alt+→：同时支持双栏详情栈与普通 Tab 中央栈。
  bool goForward() {
    final tabId = _currentTabId();
    if (tabId == null) return false;
    if (_kTwoPaneTabs.contains(tabId)) {
      final detailHist = _detailForwardHistories[tabId];
      final detail = _detailKeys[tabId]?.currentState;
      if (detailHist != null && detail != null && detailHist.canGoForward) {
        final builder = detailHist.takeNext();
        if (builder != null) {
          detailHist.replaying = true;
          detail.push(
            MaterialPageRoute(
              builder: builder,
              settings: RouteSettings(arguments: ForwardTag(builder)),
            ),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            detailHist.replaying = false;
            _onNavChanged();
          });
          return true;
        }
      }
    }
    final navHist = _navForwardHistories[tabId];
    final nav = _activeNav();
    if (navHist == null || nav == null || !navHist.canGoForward) return false;
    final builder = navHist.takeNext();
    if (builder == null) return false;
    navHist.replaying = true;
    nav.push(
      MaterialPageRoute(
        builder: builder,
        settings: RouteSettings(arguments: ForwardTag(builder)),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navHist.replaying = false;
      _onNavChanged();
    });
    return true;
  }

  NavigatorState? _activeNav() {
    final idx = widget.selectedIndex;
    if (idx < 0 || idx >= widget.visibleTabs.length) return null;
    return _navKeys[widget.visibleTabs[idx].id]?.currentState;
  }

  void _onSidebarDelta(double dx) {
    setState(() {
      _sidebarWidth = (_sidebarWidth + dx).clamp(_kMinSidebar, _kMaxSidebar);
    });
  }

  void _persistSidebarWidth() {
    // ignore: discarded_futures
    _settings.setDesktopSidebarWidth(_sidebarWidth);
  }

  void _pushInCurrentTab(WidgetBuilder builder, {String? routeName}) {
    final nav = _activeNav();
    if (nav == null) return;
    nav.push(
      MaterialPageRoute(
        builder: builder,
        settings: RouteSettings(
          name: routeName,
          arguments: ForwardTag(builder),
        ),
      ),
    );
  }

  /// 全局搜索框提交：若当前已在顶栏触发的搜索页，则平滑替换，避免无限堆叠搜索栈。
  void _submitSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    final nav = _activeNav();
    if (nav == null) return;
    Widget builder(BuildContext _) => SearchPage(initialQuery: q);
    final route = MaterialPageRoute(
      builder: builder,
      settings: RouteSettings(
        name: 'desktop_global_search',
        arguments: ForwardTag(builder),
      ),
    );
    bool topIsGlobalSearch = false;
    nav.popUntil((r) {
      topIsGlobalSearch = r.settings.name == 'desktop_global_search';
      return true;
    });
    if (topIsGlobalSearch) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  }

  void _openSidebarPlaylist(KugouPlaylistBrief playlist) {
    final nav = _activeNav();
    if (nav == null) return;
    Widget builder(BuildContext _) => PlaylistPage(
      playlist: playlist.toPlaylist(),
      isInMyFavorites: true,
      isUserCreated: playlist.type == 0,
      isDefaultFavorite: playlist.name == '我喜欢',
    );
    final route = MaterialPageRoute(
      builder: builder,
      settings: RouteSettings(
        name: 'desktop_sidebar_playlist_${playlist.id}',
        arguments: ForwardTag(builder),
      ),
    );
    bool topIsSidebarPlaylist = false;
    nav.popUntil((r) {
      final name = r.settings.name ?? '';
      topIsSidebarPlaylist = name.startsWith('desktop_sidebar_playlist_');
      return true;
    });
    if (topIsSidebarPlaylist) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  }

  void _openSettings() {
    final idx = widget.visibleTabs.indexWhere((t) => t.id == 'settings');
    if (idx >= 0) {
      _handleSidebarTabTap(idx);
      return;
    }
    _pushInCurrentTab(
      (_) => const SettingsPage(),
      routeName: 'desktop_settings',
    );
  }

  void _openAccount(bool isLoggedIn) {
    final idx = widget.visibleTabs.indexWhere((t) => t.id == 'user');
    if (idx >= 0) {
      _handleSidebarTabTap(idx);
      return;
    }
    _pushInCurrentTab(
      (_) => isLoggedIn ? const UserCenterPage() : const LoginPage(),
      routeName: 'desktop_account',
    );
  }

  void _cycleThemeMode(ThemeProvider theme) {
    final next = switch (theme.themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    unawaited(theme.setThemeMode(next));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = context.watch<ThemeProvider>();
    final kugou = context.watch<KugouProvider?>();
    final loggedIn = kugou?.isLoggedIn ?? false;
    if (_lastLoggedInState != loggedIn) {
      _lastLoggedInState = loggedIn;
      if (loggedIn) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_loadSidebarPlaylists(fromNetwork: true));
        });
      }
    }

    final wallpaperOn = theme.useBackgroundImage;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final wide = studioWideShell(context);
    final autoCompact = screenWidth < 840;
    final effectiveCollapsed = _sidebarCollapsed || autoCompact;
    final sidebarWidth = effectiveCollapsed
        ? _kCollapsedSidebar
        : (_sidebarWidth + theme.railWidthAdjustment).clamp(
            _kMinSidebar,
            _kMaxSidebar + 40,
          );

    return Material(
      color: wide ? StudioGlassPalette.of(context).canvasBase : wallpaperOn ? Colors.transparent : cs.surface,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            // 真全屏模式下隐藏一体化顶栏（由 WindowsWindowFrame 顶部悬停条按需唤出），实现真正的边缘到边缘全屏。
            ValueListenableBuilder<bool>(
              valueListenable: WindowsFullscreen.active,
              builder: (context, fullscreen, _) {
                if (isWindowsDesktop && fullscreen) {
                  return const SizedBox.shrink();
                }
                return _DesktopTopBar(
                  height: _kTopBarHeight,
                  wallpaperOn: wallpaperOn,
                  sidebarCollapsed: effectiveCollapsed,
                  onToggleSidebar: () {
                    setState(() => _sidebarCollapsed = !_sidebarCollapsed);
                  },
                  canPop: _activeCanPop(),
                  canGoForward: _activeCanGoForward(),
                  onBack: maybePop,
                  onForward: goForward,
                  searchController: _searchController,
                  searchFocusNode: _searchFocusNode,
                  onSubmitSearch: _submitSearch,
                  themeMode: theme.themeMode,
                  onCycleTheme: () => _cycleThemeMode(theme),
                  onOpenSettings: _openSettings,
                );
              },
            ),
            if (widget.header != null) widget.header!,
            Expanded(
              child: Row(
                children: [
                  if (wide)
                    StudioYesPlayRail(
                      destinations: widget.railDestinations,
                      selectedIndex: widget.selectedIndex,
                      onDestinationSelected: _handleSidebarTabTap,
                      onSettingsTap: _openSettings,
                      avatarWidget: _SidebarAccountFooter(
                        collapsed: true,
                        isLoggedIn: loggedIn,
                        userInfo: kugou?.userInfo,
                        onTap: () => _openAccount(loggedIn),
                      ),
                    )
                  else ...[
                    AnimatedContainer(
                      key: const ValueKey('desktop-sidebar'),
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: sidebarWidth,
                      child: _DesktopSidebar(
                        collapsed: effectiveCollapsed,
                        wallpaperOn: wallpaperOn,
                        railDestinations: widget.railDestinations,
                        selectedIndex: widget.selectedIndex,
                        onDestinationSelected: _handleSidebarTabTap,
                        playlists: _sidebarPlaylists,
                        loadingPlaylists: _loadingPlaylists,
                        isLoggedIn: loggedIn,
                        userInfo: kugou?.userInfo,
                        onRefreshPlaylists: () =>
                            _loadSidebarPlaylists(fromNetwork: true),
                        onOpenPlaylist: _openSidebarPlaylist,
                        onOpenAccount: () => _openAccount(loggedIn),
                      ),
                    ),
                    if (!effectiveCollapsed)
                      ResizableSplitter(
                        onDelta: _onSidebarDelta,
                        onDragEnd: _persistSidebarWidth,
                        color: wallpaperOn ? Colors.transparent : null,
                      )
                    else if (!wallpaperOn)
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: cs.outlineVariant.withValues(alpha: 0.45),
                      ),
                  ],
                  _buildContentRegion(context, wallpaperOn: wallpaperOn),
                ],
              ),
            ),
            if(!wide) const NowPlayingBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildContentRegion(BuildContext context, {required bool wallpaperOn}) {
    final tabCount = widget.visibleTabs.length;
    final cs = Theme.of(context).colorScheme;
    final content = tabCount == 0
        ? const SizedBox.shrink()
        : IndexedStack(
            index: widget.selectedIndex.clamp(0, tabCount - 1),
            children: [
              for (final tab in widget.visibleTabs)
                _visited.contains(tab.id)
                    ? _buildTabNavigator(tab.id)
                    : const SizedBox.shrink(),
            ],
          );

    return Expanded(
      child: studioWideShell(context)
          ? StudioYesPlayBody(child: ClipRect(child: content))
          : wallpaperOn
          ? content
          : Container(
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
              ),
              child: ClipRect(child: content),
            ),
    );
  }

  Widget _buildTabNavigator(String tabId) {
    return HeroControllerScope(
      controller: _tabHeroControllers.putIfAbsent(
        tabId,
        () => MaterialApp.createMaterialHeroController(),
      ),
      child: Navigator(
        key: _navKey(tabId),
        observers: [
          ForwardHistoryObserver(
            onChanged: _onNavChanged,
            history: _navForwardHistory(tabId),
          ),
        ],
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: settings,
          builder: (context) =>
              !studioWideShell(context) && _kTwoPaneTabs.contains(tabId)
              ? DesktopTwoPane(
                  master: widget.pageBuilder(tabId),
                  detailKey: _detailKey(tabId),
                  history: _detailForwardHistory(tabId),
                  detailObservers: [
                    ForwardHistoryObserver(
                      onChanged: _onNavChanged,
                      history: _detailForwardHistory(tabId),
                    ),
                  ],
                )
              : widget.pageBuilder(tabId),
        ),
      ),
    );
  }

  void _onNavChanged() {
    if (mounted) setState(() {});
  }
}

/// 桌面一体化顶部工作栏：
/// 品牌 & 侧栏切换 + 浏览器式后退/前进 + 全局搜索框 + 窗口拖动区 + 主题/设置/全屏/系统三键。
class _DesktopTopBar extends StatelessWidget {
  const _DesktopTopBar({
    required this.height,
    required this.wallpaperOn,
    required this.sidebarCollapsed,
    required this.onToggleSidebar,
    required this.canPop,
    required this.canGoForward,
    required this.onBack,
    required this.onForward,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSubmitSearch,
    required this.themeMode,
    required this.onCycleTheme,
    required this.onOpenSettings,
  });

  final double height;
  final bool wallpaperOn;
  final bool sidebarCollapsed;
  final VoidCallback onToggleSidebar;
  final bool canPop;
  final bool canGoForward;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSubmitSearch;
  final ThemeMode themeMode;
  final VoidCallback onCycleTheme;
  final VoidCallback onOpenSettings;

  IconData _themeIcon() {
    return switch (themeMode) {
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
      ThemeMode.system => Icons.brightness_auto_outlined,
    };
  }

  String _themeTooltip() {
    return switch (themeMode) {
      ThemeMode.light => '浅色主题（点击切换）',
      ThemeMode.dark => '深色主题（点击切换）',
      ThemeMode.system => '跟随系统主题（点击切换）',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final wide = studioWideShell(context);
    final compact = width < 760;

    return SizedBox(
      height: height,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: wide
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: studioYesPlayChromeHairline(context),
                  ),
                ),
              )
            : const BoxDecoration(),
        child: Material(
          color: wide
              ? studioYesPlayRailSurface(context)
              : wallpaperOn
              ? cs.surface.withValues(alpha: 0.35)
              : cs.surfaceContainerLow,
          child: Row(
          children: [
            // 左侧：品牌标识 + 侧栏折叠开关（同时支持拖动窗口）
            const SizedBox(width: 12),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: isWindowsDesktop
                  ? (_) => WindowsWindowControls.startDrag()
                  : null,
              onDoubleTap: isWindowsDesktop
                  ? () => WindowsWindowControls.toggleMaximize()
                  : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      'assets/images/app_icon.webp',
                      width: 24,
                      height: 24,
                      cacheWidth: 64,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    Text(
                      '桃音',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!wide) const SizedBox(width: 6),
            if (!wide)
              IconButton(
                iconSize: 19,
                visualDensity: VisualDensity.compact,
                tooltip: sidebarCollapsed ? '展开侧边栏' : '折叠侧边栏',
                icon: Icon(
                  sidebarCollapsed
                      ? Icons.menu_rounded
                      : Icons.menu_open_rounded,
                  color: cs.onSurfaceVariant,
                ),
                onPressed: onToggleSidebar,
              ),
            const SizedBox(width: 4),
            // 浏览器式后退 / 前进导航
            IconButton(
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              tooltip: '后退 (Alt+←)',
              icon: Icon(
                Icons.chevron_left_rounded,
                color: canPop
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: 0.28),
              ),
              onPressed: canPop ? onBack : null,
            ),
            IconButton(
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              tooltip: '前进 (Alt+→)',
              icon: Icon(
                Icons.chevron_right_rounded,
                color: canGoForward
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: 0.28),
              ),
              onPressed: canGoForward ? onForward : null,
            ),
            const SizedBox(width: 8),
            // 全局搜索框
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: compact ? 150 : 220,
                maxWidth: compact
                    ? 220
                    : wide && width >= 1440
                    ? 380
                    : 320,
              ),
              child: _DesktopSearchBox(
                controller: searchController,
                focusNode: searchFocusNode,
                onSubmit: onSubmitSearch,
              ),
            ),
            // 中间可拖拽窗口标题区
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: isWindowsDesktop
                    ? (_) => WindowsWindowControls.startDrag()
                    : null,
                onDoubleTap: isWindowsDesktop
                    ? () => WindowsWindowControls.toggleMaximize()
                    : null,
                child: const SizedBox.expand(),
              ),
            ),
            // 右侧快捷功能区
            IconButton(
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              tooltip: _themeTooltip(),
              icon: Icon(_themeIcon(), color: cs.onSurfaceVariant),
              onPressed: onCycleTheme,
            ),
            if (!wide)
              IconButton(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: '设置',
                icon: Icon(Icons.settings_outlined, color: cs.onSurfaceVariant),
                onPressed: onOpenSettings,
              ),
            if (isWindowsDesktop) ...[
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: cs.outlineVariant.withValues(alpha: 0.5),
              ),
              WindowsFullscreenCaptionButton(
                height: height,
                foreground: cs.onSurface,
              ),
              WindowsCaptionButtonRow(
                keyPrefix: 'desktop_top',
                height: height,
                foreground: cs.onSurface,
              ),
            ] else
              const SizedBox(width: 8),
          ],
        ),
      ),
      ),
    );
  }
}

/// 顶部全局搜索胶囊输入框（支持 Ctrl+K / Ctrl+F 聚焦与一键清空）。
class _DesktopSearchBox extends StatefulWidget {
  const _DesktopSearchBox({
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSubmit;

  @override
  State<_DesktopSearchBox> createState() => _DesktopSearchBoxState();
}

class _DesktopSearchBoxState extends State<_DesktopSearchBox> {
  bool _focused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.isNotEmpty;
    widget.focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    widget.controller.removeListener(_onTextChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted && _focused != widget.focusNode.hasFocus) {
      setState(() => _focused = widget.focusNode.hasFocus);
    }
  }

  void _onTextChange() {
    final next = widget.controller.text.isNotEmpty;
    if (mounted && _hasText != next) {
      setState(() => _hasText = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 32,
      decoration: BoxDecoration(
        color: _focused
            ? cs.surfaceContainerHighest
            : cs.surfaceContainerHigh.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _focused
              ? cs.primary.withValues(alpha: 0.7)
              : cs.outlineVariant.withValues(alpha: 0.45),
          width: _focused ? 1.2 : 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 16,
            color: _focused ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              contextMenuBuilder: buildAppTextContextMenu,
              textInputAction: TextInputAction.search,
              onSubmitted: widget.onSubmit,
              style: textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: cs.onSurface,
              ),
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                border: InputBorder.none,
                hintText: '搜索歌曲、歌手、歌单…',
                hintStyle: textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                ),
              ),
            ),
          ),
          if (_hasText)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  widget.controller.clear();
                  widget.focusNode.requestFocus();
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (!_focused)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                'Ctrl+K',
                style: TextStyle(
                  fontSize: 10,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 现代桌面左侧导航栏：主导航 + 快捷「我的歌单」+ 底部账号状态卡片。
class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.collapsed,
    required this.wallpaperOn,
    required this.railDestinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.playlists,
    required this.loadingPlaylists,
    required this.isLoggedIn,
    required this.userInfo,
    required this.onRefreshPlaylists,
    required this.onOpenPlaylist,
    required this.onOpenAccount,
  });

  final bool collapsed;
  final bool wallpaperOn;
  final List<NavigationRailDestination> railDestinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<KugouPlaylistBrief> playlists;
  final bool loadingPlaylists;
  final bool isLoggedIn;
  final KugouUserDetail? userInfo;
  final VoidCallback onRefreshPlaylists;
  final ValueChanged<KugouPlaylistBrief> onOpenPlaylist;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: wallpaperOn
          ? Colors.transparent
          : cs.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                collapsed ? 8 : 10,
                10,
                collapsed ? 8 : 10,
                12,
              ),
              children: [
                if (!collapsed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                    child: Text(
                      '导航',
                      style: textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                for (int i = 0; i < railDestinations.length; i++)
                  _SidebarNavItem(
                    icon: i == selectedIndex
                        ? railDestinations[i].selectedIcon
                        : railDestinations[i].icon,
                    label: railDestinations[i].label,
                    selected: i == selectedIndex,
                    collapsed: collapsed,
                    onTap: () => onDestinationSelected(i),
                  ),
                if (!collapsed) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 4, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '我的歌单',
                            style: textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        if (isLoggedIn)
                          Tooltip(
                            message: '刷新歌单',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: loadingPlaylists
                                  ? null
                                  : onRefreshPlaylists,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: loadingPlaylists
                                    ? SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.6,
                                          color: cs.primary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.refresh_rounded,
                                        size: 15,
                                        color: cs.onSurfaceVariant,
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (playlists.isNotEmpty)
                    for (final playlist in playlists.take(24))
                      _SidebarPlaylistItem(
                        playlist: playlist,
                        onTap: () => onOpenPlaylist(playlist),
                      )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: isLoggedIn ? onRefreshPlaylists : onOpenAccount,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(
                              alpha: 0.4,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isLoggedIn
                                    ? Icons.queue_music_rounded
                                    : Icons.login_rounded,
                                size: 16,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isLoggedIn ? '点击同步云端歌单' : '登录同步云端歌单',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          // 底部账号状态区
          Divider(
            height: 1,
            thickness: 1,
            color: cs.outlineVariant.withValues(alpha: 0.35),
          ),
          _SidebarAccountFooter(
            collapsed: collapsed,
            isLoggedIn: isLoggedIn,
            userInfo: userInfo,
            onTap: onOpenAccount,
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final Widget icon;
  final Widget label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  String _extractLabelText() {
    final l = widget.label;
    if (l is Text && l.data != null) return l.data!;
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = widget.selected ? cs.onSecondaryContainer : cs.onSurfaceVariant;
    final bg = widget.selected
        ? cs.secondaryContainer
        : (_hovered
              ? cs.onSurface.withValues(alpha: 0.06)
              : Colors.transparent);

    final content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: SizedBox(
              height: 40,
              child: widget.collapsed
                  ? Center(
                      child: IconTheme.merge(
                        data: IconThemeData(color: fg, size: 21),
                        child: widget.icon,
                      ),
                    )
                  : Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 3,
                          height: widget.selected ? 18 : 0,
                          margin: const EdgeInsets.only(left: 4, right: 9),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        IconTheme.merge(
                          data: IconThemeData(color: fg, size: 20),
                          child: widget.icon,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 13.5,
                              color: widget.selected
                                  ? cs.onSecondaryContainer
                                  : cs.onSurface,
                              fontWeight: widget.selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: widget.label,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );

    if (widget.collapsed) {
      final tip = _extractLabelText();
      if (tip.isNotEmpty) {
        return Tooltip(message: tip, child: content);
      }
    }
    return content;
  }
}

class _SidebarPlaylistItem extends StatefulWidget {
  const _SidebarPlaylistItem({
    required this.playlist,
    required this.onTap,
  });

  final KugouPlaylistBrief playlist;
  final VoidCallback onTap;

  @override
  State<_SidebarPlaylistItem> createState() => _SidebarPlaylistItemState();
}

class _SidebarPlaylistItemState extends State<_SidebarPlaylistItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isFav = widget.playlist.name == '我喜欢';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Material(
          color: _hovered
              ? cs.onSurface.withValues(alpha: 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  if (isFav)
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 14,
                        color: cs.primary,
                      ),
                    )
                  else
                    SmartArtworkImage(
                      artworkUri: widget.playlist.coverUrl,
                      size: 26,
                      borderRadius: 6,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: cs.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  if (widget.playlist.songCount > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${widget.playlist.songCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarAccountFooter extends StatelessWidget {
  const _SidebarAccountFooter({
    required this.collapsed,
    required this.isLoggedIn,
    required this.userInfo,
    required this.onTap,
  });

  final bool collapsed;
  final bool isLoggedIn;
  final KugouUserDetail? userInfo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final avatarUrl = userInfo?.avatar;
    final displayName = isLoggedIn
        ? (userInfo?.nickname?.trim().isNotEmpty == true
              ? userInfo!.nickname!.trim()
              : '已登录账号')
        : '点击登录账号';

    final avatar = CircleAvatar(
      radius: 15,
      backgroundColor: cs.primaryContainer,
      backgroundImage: (avatarUrl != null && avatarUrl.isNotEmpty)
          ? CachedNetworkImageProvider(avatarUrl)
          : null,
      child: (avatarUrl == null || avatarUrl.isEmpty)
          ? Icon(
              isLoggedIn ? Icons.person_rounded : Icons.person_outline_rounded,
              size: 16,
              color: cs.onPrimaryContainer,
            )
          : null,
    );

    if (collapsed) {
      return Tooltip(
        message: displayName,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(child: avatar),
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                  Text(
                    isLoggedIn ? '个人中心与云端同步' : '同步收藏歌单与VIP音质',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
