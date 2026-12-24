import '../../core/layout/adaptive_navigator.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_empty_state.dart';
import 'package:provider/provider.dart';
import 'package:m3e_core/m3e_core.dart';

import '../../core/glass/glass_mode.dart';
import '../../core/services/song_download_service.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/utils/app_text_context_menu.dart';
import '../../core/utils/app_toast.dart';
import '../../core/utils/entry_transition_gate.dart';
import '../../data/models/album.dart';
import '../../data/models/song.dart';
import '../../data/repositories/collected_playlist_store.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_collection_notifier.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/studio_motion/studio_motion.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import '../../services/kugou_api/kugou_models.dart';
import '../../widgets/glass/glass_controls.dart';
import '../../widgets/glass/glass_sheet.dart';
import '../../widgets/keyboard_expand_sheet.dart';
import '../../widgets/m3e_sort_sheet.dart';
import '../../widgets/playlist_comments_view.dart';
import '../../widgets/playlist_cover_hero.dart';
import '../../widgets/scroll_aware_app_bar.dart';
import '../../widgets/song_list_item.dart';
import '../crystal_ui/crystal_ui_kit.dart';
import '../player/secondary_mini_player.dart';

class AlbumDetailPage extends StatefulWidget {
  final Album album;

  const AlbumDetailPage({super.key, required this.album});

  @override
  State<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

enum _SortBy { time, title, duration }

class _AlbumDetailPageState extends State<AlbumDetailPage> {
  bool _isLoading = true;
  List<Song> _songs = [];
  String? _error;
  KugouAlbumDetail? _albumDetail;

  /// 页头真实封面是否已拿到加载完成的图片。喂给 `PlaylistCoverHero.destReady`：
  /// 进场飞行落位要等它变 true 才撤走，否则交接瞬间露出的是页头的兜底占位。
  final ValueNotifier<bool> _headerCoverReady = ValueNotifier<bool>(false);

  /// 进场转场动画（在任何 await 之前捕获，见 [_startLoadingAfterEntry]）。
  Animation<double>? _entryAnim;

  // 排序
  _SortBy _sortBy = _SortBy.time;
  bool _sortAscending = true;

  // 专辑内搜索
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  // 定位正在播放歌曲
  String? _highlightSongId;

  // 专辑介绍展开/折叠
  bool _isDescriptionExpanded = false;

  // 收藏状态
  bool _isCollected = false;
  String? _collectedListId;

  // 滚动监听
  final ScrollController _scrollController = ScrollController();
  double _scrollOffset = 0;
  double _lastReportedOffset = 0;

  // 缓存的过滤/排序结果
  List<Song>? _cachedDisplaySongs;
  String? _lastSearchQuery;
  _SortBy? _lastSortBy;
  bool? _lastSortAscending;

  List<Song> get _displaySongs {
    if (_cachedDisplaySongs != null &&
        _lastSearchQuery == _searchQuery &&
        _lastSortBy == _sortBy &&
        _lastSortAscending == _sortAscending) {
      return _cachedDisplaySongs!;
    }
    _rebuildDisplaySongs();
    return _cachedDisplaySongs!;
  }

  void _rebuildDisplaySongs() {
    List<Song> list;
    if (_searchQuery.isEmpty) {
      list = List.of(_songs);
    } else {
      final q = _searchQuery.toLowerCase();
      list = _songs.where((s) {
        return s.title.toLowerCase().contains(q) ||
            s.artist.toLowerCase().contains(q) ||
            (s.album?.toLowerCase().contains(q) ?? false);
      }).toList();
    }
    // 预建 id→下标 map：「时间」排序用原列表位置做键，
    // 避免 indexOf 在比较器里 O(N²) 扫描（与 playlist_song_sort 同一做法）。
    final rank = <String, int>{
      for (var i = 0; i < _songs.length; i++) _songs[i].id: i,
    };
    int indexRank(Song song) => rank[song.id] ?? _songs.length;
    list.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case _SortBy.time:
          cmp = indexRank(a).compareTo(indexRank(b));
          break;
        case _SortBy.title:
          cmp = a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
          break;
        case _SortBy.duration:
          cmp = a.duration.compareTo(b.duration);
          break;
      }
      return _sortAscending ? cmp : -cmp;
    });
    _cachedDisplaySongs = list;
    _lastSearchQuery = _searchQuery;
    _lastSortBy = _sortBy;
    _lastSortAscending = _sortAscending;
  }

  void _invalidateDisplaySongs() {
    _cachedDisplaySongs = null;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // 转场动画对象必须在任何 await 之前抓好：让路逻辑之后不再碰 context。
      _entryAnim = ModalRoute.of(context)?.animation;
      _checkCollected();
      await _startLoadingAfterEntry();
    });
  }

  /// 进场转场收敛后才开始拉专辑详情/歌曲。
  ///
  /// `_fetchAlbum` 是两次 HTTP + 逐首 `toSong()` 映射，全跑在 UI 线程；落在转场
  /// 那几十帧里会把封面连贯过渡顶停（与 playlist_page 同一教训，见
  /// `lib/core/utils/entry_transition_gate.dart`）。页头现在首帧即渲染，所以动画
  /// 期间页面并不空。超时兜底由 `waitUntilEntrySettled` 保证，不会不加载。
  /// 转场后还要让过底栏收起动画（同 playlist_page，见 `waitUntilBottomChromeSettled`）。
  Future<void> _startLoadingAfterEntry() async {
    final waited = await waitUntilEntrySettled(_entryAnim);
    if (!mounted) return;
    // completed 回调跑在帧的动画阶段，再让出一帧，首屏列表构建才不挤进转场末帧。
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (waited > 0) {
      // ignore: avoid_print
      print('[FlashTrace] AlbumDetailPage 让路转场 ${waited}ms '
          'id=${widget.album.id}');
    }
    await waitUntilBottomChromeSettled(context);
    if (!mounted) return;
    await _fetchAlbum();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _headerCoverReady.dispose();
    super.dispose();
  }

  final _tableKey = GlobalKey();

  void _onScroll() {
    if (!mounted || _tableKey.currentContext != null) return;
    final offset = _scrollController.offset;
    if ((offset - _lastReportedOffset).abs() > 1.0) {
      _lastReportedOffset = offset;
      _scrollOffset = offset;
      setState(() {});
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchQuery = '';
        _searchController.clear();
        _invalidateDisplaySongs();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _searchFocusNode.requestFocus();
        });
      }
    });
  }

  void _scrollToPlayingSong() {
    final player = context.read<PlayerProvider>();
    final currentSong = player.currentSong;
    if (currentSong == null) return;

    final displayList = _displaySongs;
    final index = displayList.indexWhere((s) => s.id == currentSong.id);
    if (index == -1) return;

    if (_tableKey.currentContext != null) {
      StudioTrackTable.reveal(_scrollController, index);
      return;
    }
    setState(() => _highlightSongId = currentSong.id);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlightSongId = null);
    });

    const itemHeight = 72.0;
    final targetOffset = index * itemHeight;
    _scrollController.animateTo(
      targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _fetchAlbum() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final api = KugouApiClient();
      final detailFuture = api.getAlbumDetail(widget.album.id);
      final songsFuture = api.getAlbumSongsAll(widget.album.id);

      final results = await Future.wait([detailFuture, songsFuture]);

      if (!mounted) return;
      final detail = results[0] as KugouAlbumDetail?;
      final songsResult = results[1] as KugouAlbumSongs?;

      setState(() {
        _albumDetail = detail;
        _songs = songsResult?.songs.map((e) => e.toSong()).toList() ?? [];
        _invalidateDisplaySongs();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    }
    setState(() {
      _isLoading = false;
    });
  }

  // ==================== 收藏 ====================

  Future<void> _checkCollected() async {
    final api = KugouApiClient();
    if (!api.isLoggedIn) return;

    final cached = await CollectedPlaylistStore.getListId(widget.album.id);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _isCollected = true;
          _collectedListId = cached;
        });
      }
      return;
    }

    final listid = await _findCollectedListId(api);
    if (listid != null && mounted) {
      await CollectedPlaylistStore.setListId(widget.album.id, listid);
      setState(() {
        _isCollected = true;
        _collectedListId = listid;
      });
    }
  }

  Future<String?> _findCollectedListId(KugouApiClient api) async {
    try {
      final result = await api.getUserPlaylist(pagesize: 50);
      if (result == null) return null;
      final data = result['data'];
      List<dynamic>? list;
      if (data is List) {
        list = data;
      } else if (data is Map<String, dynamic>) {
        list = data['info'] as List<dynamic>?;
        list ??= data['list'] as List<dynamic>?;
      }
      if (list == null) return null;
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          final gid = item['global_collection_id']?.toString() ?? '';
          final name = item['name']?.toString() ?? '';
          if (gid == widget.album.id || name == widget.album.name) {
            return item['listid']?.toString();
          }
        }
      }
    } catch (e) {
      // 忽略
    }
    return null;
  }

  Future<void> _collectAlbum() async {
    final api = KugouApiClient();
    if (!api.isLoggedIn) {
      if (mounted) {
        showToast('请先登录', long: true);
      }
      return;
    }

    // 乐观更新：立即显示已收藏状态
    setState(() {
      _isCollected = true;
    });

    try {
      String artistId = _albumDetail?.artistId ?? '';
      if (artistId.isEmpty && _songs.isNotEmpty) {
        artistId = _songs.first.artistId ?? '';
      }
      final result = await api.collectAlbum(
        widget.album.name,
        artistId: artistId,
        albumId: widget.album.id,
      );
      if (result == null) {
        // 回滚
        if (mounted) {
          setState(() { _isCollected = false; });
          showToast('收藏失败，请重试', long: true);
        }
        return;
      }
      String? newId = await _findCollectedListId(api);
      await CollectedPlaylistStore.setListId(widget.album.id, newId);
      if (mounted) {
        setState(() { _collectedListId = newId; });
        context.read<PlaylistCollectionNotifier>().notifyChanged();
      }
    } catch (e) {
      // 回滚
      if (mounted) {
        setState(() { _isCollected = false; });
        showToast('收藏失败', long: true);
      }
    }
  }

  Future<void> _uncollectAlbum() async {
    final api = KugouApiClient();
    if (!api.isLoggedIn) return;

    // 乐观更新：立即显示未收藏状态
    setState(() {
      _isCollected = false;
    });

    String? listId = await CollectedPlaylistStore.getListId(widget.album.id);
    listId ??= _collectedListId;
    listId ??= await _findCollectedListId(api);
    if (listId == null || listId.isEmpty) {
      if (mounted) {
        setState(() { _isCollected = true; });
        showToast('找不到收藏记录，无法取消', long: true);
      }
      return;
    }

    try {
      final result = await api.deletePlaylist(listId, type: 0);
      if (result != null && mounted) {
        await CollectedPlaylistStore.remove(widget.album.id);
        setState(() { _collectedListId = null; });
        context.read<PlaylistCollectionNotifier>().notifyChanged();
      } else if (mounted) {
        // 回滚
        setState(() { _isCollected = true; });
        showToast('取消收藏失败，请重试', long: true);
      }
    } catch (e) {
      if (mounted) {
        // 回滚
        setState(() { _isCollected = true; });
        showToast('取消收藏失败', long: true);
      }
    }
  }

  // ==================== 评论 ====================

  void _showCommentsSheet(BuildContext context) {
    const minChildSize = 0.3;
    const maxChildSize = 1.0;
    showGlassModalSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => KeyboardExpandScrollableSheet(
        // Windows 桌面用鼠标时内容区拖不动托盘（Flutter 默认不含鼠标拖拽），
        // 默认就开到近全屏；顶部标题区仍可用鼠标拖到 1.0 或收回。
        initialChildSize: commentSheetInitialChildSize(),
        minChildSize: minChildSize,
        // 允许拖到最顶部（全屏高度），与歌曲评论托盘同口径；键盘弹出时
        // 也展开到这里，否则打字时列表被托盘比例限制成一条缝
        maxChildSize: maxChildSize,
        builderWithController: (context, scrollController, sheetController) {
          final colorScheme = Theme.of(context).colorScheme;
          return Column(
            children: [
              DraggableSheetHeader(
                controller: sheetController,
                minChildSize: minChildSize,
                maxChildSize: maxChildSize,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.comment_outlined,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const Gap(AppSpacing.sm),
                      Text(
                        '评论',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: PlaylistCommentsView(
                  specialId: widget.album.globalCollectionId ?? widget.album.id,
                  commentType: 'album',
                  scrollController: scrollController,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==================== UI ====================

  Widget _sortButton() => M3ESortButton<_SortBy>(
    glass: kLiquidGlassSupported && kLiquidGlassEnabled.value,
    tooltip: '排序',
    // 图标随升/降序切换（与歌单页一致）
    icon: _sortAscending
        ? Icons.arrow_upward_rounded
        : Icons.arrow_downward_rounded,
    current: _sortBy,
    options: const [
      (value: _SortBy.time, label: '专辑顺序'),
      (value: _SortBy.title, label: '歌曲名称'),
      (value: _SortBy.duration, label: '时长'),
    ],
    onPicked: (value) {
      setState(() {
        _sortBy = value;
        _sortAscending = true;
        _invalidateDisplaySongs();
      });
    },
    ascending: _sortAscending,
    onDirectionChanged: (ascending) {
      setState(() {
        _sortAscending = ascending;
        _invalidateDisplaySongs();
      });
    },
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kLiquidGlassEnabled,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) => _buildDetail(context, box.maxWidth),
    ),
  );

  Widget _buildDetail(BuildContext context, double width) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final theme = context.watch<ThemeProvider>();
    final useBackgroundImage = theme.useBackgroundImage;
    final studio = studioSurfaceEnabled(context);
    final expressive = studioExpressiveSurfaceEnabled(context);
    final narrow = (expressive ? width : MediaQuery.sizeOf(context).width) < 840;
    final separateHeader = expressive || narrow;
    final floor = separateHeader ? StudioGlassPalette.of(context).canvasBase : null;
    final solid = studio && theme.studioCanvasStyle != StudioCanvasStyle.followTheme;
    final fade = ((_scrollOffset -
                    (separateHeader
                        ? 210
                        : DetailPaneContent.headerHeight(context, 280) -
                              kToolbarHeight)) /
                60.0)
        .clamp(0.0, 1.0);
    // 详情没有封面时保留入口传来的专辑图。
    final apiAlbum = _albumDetail?.toAlbum();
    final displayAlbum = apiAlbum != null
        ? (apiAlbum.artworkUri == null && widget.album.artworkUri != null
            ? apiAlbum.copyWith(artworkUri: widget.album.artworkUri)
            : apiAlbum)
        : widget.album;
    final description = _albumDetail?.description;
    final year = RegExp(r'^[0-9]{4}').firstMatch(_albumDetail?.publishDate ?? '')?.group(0);

    void play(bool shuffle) {
      final songs = _displaySongs;
      if (songs.isNotEmpty) {
        context.read<PlayerProvider>().playOnlinePlaylist(
          shuffle ? (List<Song>.of(songs)..shuffle()) : songs,
          0,
        );
      }
    }

    final poster = StudioCoverPoster(
      kind: expressive && !narrow ? '专辑' : null,
      description: description,
      onMore: () => showGlassModalSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.comment_outlined),
                title: const Text('评论'),
                onTap: () {
                  Navigator.pop(sheet);
                  _showCommentsSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.my_location),
                title: const Text('定位正在播放'),
                onTap: () {
                  Navigator.pop(sheet);
                  _scrollToPlayingSong();
                },
              ),
            ],
          ),
        ),
      ),
      artwork: displayAlbum.artworkUri,
      tag: albumCoverHeroTag(widget.album.id),
      title: displayAlbum.name,
      subtitle:
          '${_songs.isEmpty ? displayAlbum.songCount : _songs.length} 首 · ${displayAlbum.artist}${narrow && year != null ? ' · $year' : ''}',
      onPlay: () => play(false),
      onShuffle: () => play(true),
      onDownload: () => SongDownloadService.showBatchDownloadDialog(
        context,
        _displaySongs,
        playlistTitle: widget.album.name,
      ),
      collected: _isCollected,
      onFavorite: _isCollected ? _uncollectAlbum : _collectAlbum,
    );

    if (expressive && !narrow && _error == null) {
      return StudioTrackTable(
        key: _tableKey,
        poster: poster,
        songs: _displaySongs,
        controller: _scrollController,
        search: _searchController,
        loading: _isLoading,
        onSearch: (value) => setState(() {
          _isSearching = value.isNotEmpty;
          _searchQuery = value;
          _invalidateDisplaySongs();
        }),
        sort: _sortButton(),
        onPlay: (i) =>
            context.read<PlayerProvider>().playOnlinePlaylist(_displaySongs, i),
      );
    }
    return Scaffold(
      backgroundColor: floor,
      body: SecondaryMiniPlayerHost(
        // 页头恒渲染：封面连贯过渡的**终点**必须在转场期间就存在，否则飞行只能
        // 等页面滑完后单独补飞（与 playlist_page 同一教训）。加载态降级成列表区的
        // 占位 sliver（见下方 `if (_isLoading)`），不再整页替换。
        // 错误仍走整页错误页——失败发生在转场之后，观感与改动前一致。
        child: _error != null
            ? _buildError(context, colorScheme)
            : Column(
                  children: [
                    Expanded(
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverAppBar(
                          expandedHeight: separateHeader
                              ? kToolbarHeight
                              : DetailPaneContent.headerHeight(context, 280),
                            pinned: true,
                            // 玻璃模式换成正圆玻璃返回键；关闭时回落 Material 自动 leading。
                            leading: glassBackLeading(context),
                            // 背景图模式：顶栏恒透明——flexibleSpace 是普通 Stack
                            // （非 FlexibleSpaceBar，折叠时不产生视差位移，壁纸层顶部
                            // 固定裁剪），任意滚动位置壁纸都与主体背景对齐、不透 UI；
                            // 非背景图：上划渐变到 surface（遮住列表不穿透）
                            // 玻璃：顶栏透明让内容从栏下透出；壁纸：恒透明；
                            // 其余走主页同款 surface alpha 渐变（不再 lerp 发灰）。
                          backgroundColor: separateHeader
                              ? floor
                              : (kLiquidGlassSupported &&
                                        kLiquidGlassEnabled.value) ||
                                    useBackgroundImage
                                ? Colors.transparent
                                : solid
                                    ? StudioGlassPalette.of(context).canvasBase.withValues(alpha: fade * .94)
                                    : colorScheme.surface.withValues(alpha: fade),
                            surfaceTintColor: Colors.transparent,
                            scrolledUnderElevation: 0,
                            actions: [
                              if (_songs.isNotEmpty)
                                AppIconButton(
                                  icon: Icon(_isSearching ? Icons.close : Icons.search,
                                ),
                                  onPressed: _toggleSearch,
                                ),
                              if (_songs.isNotEmpty)
                                AppIconButton(
                                  icon: const Icon(Icons.comment_outlined),
                                  onPressed: () => _showCommentsSheet(context),
                                  tooltip: '评论',
                                ),
                              if (_songs.isNotEmpty)
                                AppIconButton(
                                  icon: const Icon(Icons.my_location),
                                  onPressed: _scrollToPlayingSong,
                                  tooltip: '定位正在播放',
                                ),
                              if (_songs.isNotEmpty)
                                _sortButton(),
                            ],
                            title: Opacity(
                              opacity: fade,
                              child: Text(
                                displayAlbum.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600,
                              ),
                              ),
                            ),
                          flexibleSpace: separateHeader
                              ? null
                              : ClipRect(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  // 折叠时 flexibleSpace 高度从 224px 缩到 0：
                                  // 封面随可用高度平滑缩放（140 → 0）而非固定
                                  // 140 被视口上边界截断，避免 RenderFlex
                                  // overflow；可用高度不足以容纳封面+文字时
                                  // 文字淡出。与歌单页（playlist_page.dart）
                                  // 的防溢出方案保持一致。
                                  final safeTop = MediaQuery.paddingOf(context,
                                ).top;
                                  final availH = (constraints.maxHeight - 64 - safeTop)
                                      .clamp(0.0, constraints.maxHeight);
                                  final coverSize = availH.clamp(0.0, 140.0);
                                  // 标题透明度连续映射：可用高度充足时全显示，
                                  // 折叠到阈值以下时淡出，实现平滑过渡。
                                  final textOpacity = ((availH - 100) / 22).clamp(0.0, 1.0,
                                );
                                  final bool crystal = isCrystalUi(context);
                                  final Color gold = crystalGoldColor(context);
                                  final Widget albumCoverHero = PlaylistCoverHero(
                                    tag: albumCoverHeroTag(widget.album.id),
                                    radius: crystal
                                        ? BorderRadius.zero
                                        : AppRadius.mdAll,
                                    destReady: _headerCoverReady,
                                    child: displayAlbum.artworkUri != null
                                        ? CachedNetworkImage(
                                            imageUrl: displayAlbum.artworkUri!,
                                            memCacheWidth: 420,
                                            memCacheHeight: 420,
                                            fadeOutDuration: Duration.zero,
                                            fadeInDuration: Duration.zero,
                                            imageBuilder: (context, provider) {
                                              if (!_headerCoverReady.value) {
                                                WidgetsBinding.instance
                                                    .addPostFrameCallback((_) {
                                                      if (mounted) {
                                                        _headerCoverReady
                                                                .value =
                                                            true;
                                                      }
                                                    });
                                              }
                                              return Image(
                                                image: ResizeImage(
                                                  provider,
                                                  width: 420,
                                                  height: 420,
                                                ),
                                                fit: BoxFit.cover,
                                              );
                                            },
                                            fit: BoxFit.cover,
                                            placeholder: (_, _) => Container(
                                              color: colorScheme
                                                  .surfaceContainerHighest,
                                              child: Icon(
                                                Icons.album,
                                                size: 48,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                            errorWidget: (_, _, _) => Container(
                                              color: colorScheme
                                                  .surfaceContainerHighest,
                                              child: Icon(
                                                Icons.album,
                                                size: 48,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          )
                                        : Container(
                                            color: colorScheme
                                                .surfaceContainerHighest,
                                            child: Icon(
                                              Icons.album,
                                              size: 48,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                  );
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          gradient: solid ? null : LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              crystal
                                                  ? colorScheme.primaryContainer
                                                      .withValues(
                                                        alpha:
                                                            useBackgroundImage
                                                            ? 0.24
                                                            : 0.42,
                                                      )
                                                  : (useBackgroundImage
                                                        ? colorScheme
                                                            .primaryContainer
                                                            .withValues(
                                                              alpha: 0.35,
                                                            )
                                                        : colorScheme
                                                            .primaryContainer),
                                              colorScheme.surface.withValues(
                                                alpha: 0,
                                              ),
                                            ],
                                          ),
                                          border: crystal
                                              ? Border(
                                                  bottom: BorderSide(
                                                    color: gold.withValues(
                                                      alpha: 0.28,
                                                    ),
                                                    width: 0.7,
                                                  ),
                                                )
                                              : null,
                                        ),
                                        child: SafeArea(
                                          bottom: !studio,
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              AppSpacing.xl,
                                              AppSpacing.xxxl,
                                              AppSpacing.xl,
                                              AppSpacing.lg,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                crystal && coverSize > 8
                                                    ? CrystalArtworkFrame(
                                                        size: (coverSize - 3.0)
                                                            .clamp(0.0, 140.0),
                                                        bevel: 9,
                                                        padding: 1.5,
                                                        child: albumCoverHero,
                                                      )
                                                    : SizedBox(
                                                        width: coverSize,
                                                        height: coverSize,
                                                        child: albumCoverHero,
                                                      ),
                                                const Gap(AppSpacing.xl),
                                                Expanded(
                                                  child: SizedBox(
                                                    height: availH,
                                                    child: Align(
                                                      alignment:
                                                          Alignment.bottomLeft,
                                                      child: ClipRect(
                                                        child: Opacity(
                                                          opacity: textOpacity,
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              if (crystal) ...[
                                                                Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    CrystalDiamond(
                                                                      size: 5,
                                                                      color: colorScheme
                                                                          .primary,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 7,
                                                                    ),
                                                                    Text(
                                                                      'ALBUM // EDITION',
                                                                      style: TextStyle(
                                                                        color: colorScheme
                                                                            .primary,
                                                                        fontSize:
                                                                            10,
                                                                        fontWeight:
                                                                            FontWeight
                                                                                .w600,
                                                                        letterSpacing:
                                                                            1.5,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                                const SizedBox(
                                                                  height: 6,
                                                                ),
                                                              ],
                                                              Text(
                                                                displayAlbum
                                                                    .name,
                                                                maxLines: 2,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: textTheme
                                                                    .headlineSmall
                                                                    ?.copyWith(
                                                                      fontWeight: crystal
                                                                          ? FontWeight
                                                                                .w500
                                                                          : FontWeight
                                                                                .bold,
                                                                      letterSpacing: crystal
                                                                          ? 1.0
                                                                          : null,
                                                                    ),
                                                              ),
                                                              if (displayAlbum
                                                                  .artist
                                                                  .isNotEmpty) ...[
                                                                const Gap(
                                                                  AppSpacing.xs,
                                                                ),
                                                                Text(
                                                                  displayAlbum
                                                                      .artist,
                                                                  style: textTheme
                                                                      .bodyMedium
                                                                      ?.copyWith(
                                                                        letterSpacing: crystal
                                                                            ? 0.4
                                                                            : null,
                                                                        color: colorScheme
                                                                            .onSurfaceVariant,
                                                                      ),
                                                                ),
                                                              ],
                                                              const Gap(
                                                                AppSpacing.xs,
                                                              ),
                                                              Text(
                                                                '${_songs.isNotEmpty ? _songs.length : displayAlbum.songCount} 首歌曲',
                                                                style: textTheme
                                                                    .labelMedium
                                                                    ?.copyWith(
                                                                      letterSpacing: crystal
                                                                          ? 0.5
                                                                          : null,
                                                                      color: colorScheme
                                                                          .onSurfaceVariant,
                                                                    ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                        ),
                        if (separateHeader)
                          SliverToBoxAdapter(
                            child: narrow ? poster.compactHeader() : poster,
                          ),
                          // 专辑元数据（发行时间 / 语言）
                          // 上游 /kmr/v2/albums 一直在返回 publish_date 与 language，
                          // 此前模型未接 language、页面也没展示任何一项（discussion #252：
                          // 「专辑界面介绍更加详细」）。有值才渲染，无值不占位。
                          if ((_albumDetail?.publishDate != null &&
                                  _albumDetail!.publishDate!.isNotEmpty) ||
                              (_albumDetail?.language != null &&
                                  _albumDetail!.language!.isNotEmpty))
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.none),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                    borderRadius: AppRadius.mdAll,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (_albumDetail?.publishDate != null &&
                                          _albumDetail!.publishDate!.isNotEmpty)
                                        _buildAlbumMetaRow(
                                          context,
                                          icon: Icons.event_outlined,
                                          label: '发行时间',
                                          value: _albumDetail!.publishDate!,
                                        ),
                                      if (_albumDetail?.publishDate != null &&
                                          _albumDetail!.publishDate!.isNotEmpty &&
                                          _albumDetail?.language != null &&
                                          _albumDetail!.language!.isNotEmpty)
                                        const Gap(AppSpacing.sm),
                                      if (_albumDetail?.language != null &&
                                          _albumDetail!.language!.isNotEmpty)
                                        _buildAlbumMetaRow(
                                          context,
                                          icon: Icons.translate_outlined,
                                          label: '语言',
                                          value: _albumDetail!.language!,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          // 专辑介绍
                          if (description != null && description.isNotEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.none,
                              ),
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _isDescriptionExpanded = !_isDescriptionExpanded;
                                    });
                                  },
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(AppSpacing.md),
                                    decoration: BoxDecoration(
                                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                      borderRadius: AppRadius.mdAll,
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(Icons.info_outline, size: 16, color: colorScheme.onSurfaceVariant,
                                          ),
                                            const Gap(AppSpacing.sm),
                                            Text(
                                              '专辑介绍',
                                              style: textTheme.labelLarge?.copyWith(color: colorScheme.onSurfaceVariant,
                                                ),
                                            ),
                                            const Spacer(),
                                            AnimatedRotation(
                                              turns: _isDescriptionExpanded ? 0.5 : 0,
                                              duration: const Duration(milliseconds: 200,
                                            ),
                                              child: Icon(Icons.keyboard_arrow_down, size: 20, color: colorScheme.onSurfaceVariant,
                                            ),
                                            ),
                                          ],
                                        ),
                                        const Gap(AppSpacing.sm),
                                        AnimatedSize(
                                          duration: const Duration(milliseconds: 250,
                                        ),
                                          curve: Curves.easeInOut,
                                          alignment: Alignment.topCenter,
                                          clipBehavior: Clip.hardEdge,
                                          child: Text(
                                            description,
                                            maxLines: _isDescriptionExpanded ? null : 2,
                                            overflow: _isDescriptionExpanded ? null : TextOverflow.ellipsis,
                                            style: textTheme.bodyMedium?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                              height: 1.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          // 搜索栏
                          if (_isSearching)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.none,
                              ),
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  contextMenuBuilder: buildAppTextContextMenu,
                                  decoration: InputDecoration(
                                    hintText: '搜索专辑内的歌曲...',
                                    prefixIcon: const Icon(Icons.search),
                                    suffixIcon: _searchQuery.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(Icons.clear),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() {
                                                _searchQuery = '';
                                                _invalidateDisplaySongs();
                                              });
                                            },
                                          )
                                        : null,
                                    filled: true,
                                    fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                    border: OutlineInputBorder(
                                      borderRadius: AppRadius.xlAll,
                                      borderSide: BorderSide.none,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md,
                                  ),
                                  ),
                                  onChanged: (value) {
                                    setState(() {
                                      _searchQuery = value;
                                      _invalidateDisplaySongs();
                                    });
                                  },
                                ),
                              ),
                            ),
                          // 加载中：歌曲区只挂占位，页头/介绍首帧即渲染（见 body 处说明）。
                          // 原实现整页加载闸门期间只有转圈，页头（封面连贯过渡的终点实体）
                          // 要等专辑详情回来才存在，观感变成「先看加载、再看到动画」。
                          if (_isLoading)
                            const SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 48),
                                child: Center(child: M3ELoadingIndicator()),
                              ),
                            ),
                          // 播放按钮 + 收藏红心
                        if (!_isLoading && !separateHeader)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm,
                            ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () {
                                        final songs = _displaySongs;
                                        if (songs.isNotEmpty) {
                                          context.read<PlayerProvider>().playOnlinePlaylist(songs, 0);
                                        }
                                      },
                                      icon: const Icon(Icons.play_arrow),
                                      label: Text(
                                        '播放全部${_isSearching && _searchQuery.isNotEmpty ? ' (${_displaySongs.length})' : ''}',
                                      ),
                                    ),
                                  ),
                                  const Gap(AppSpacing.md),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        final songs = _displaySongs;
                                        if (songs.isNotEmpty) {
                                          final shuffled = List<Song>.from(songs)..shuffle();
                                          context.read<PlayerProvider>().playOnlinePlaylist(shuffled, 0);
                                        }
                                      },
                                      icon: const Icon(Icons.shuffle),
                                      label: const Text('随机播放'),
                                    ),
                                  ),
                                  const Gap(AppSpacing.sm),
                                  IconButton.filledTonal(
                                    tooltip: '批量下载专辑歌曲',
                                    onPressed: () => SongDownloadService
                                        .showBatchDownloadDialog(
                                          context,
                                          _displaySongs,
                                          playlistTitle: widget.album.name,
                                        ),
                                    icon: const Icon(Icons.download_rounded),
                                  ),
                                  const Gap(AppSpacing.md),
                                  IconButton.filledTonal(
                                    onPressed: _isCollected ? _uncollectAlbum : _collectAlbum,
                                    icon: Icon(
                                      _isCollected ? Icons.favorite : Icons.favorite_border,
                                      color: _isCollected ? colorScheme.error : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // 歌曲列表
                          // SliverPadding 补 6：SongListItem 自带 10dp，6+10=16 才能与
                          // 上方介绍块 / 搜索框的页面边距对齐（原先是 10，比同页其它内容浅 6）。
                          if (!_isLoading)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index,
                          ) {
                                final song = _displaySongs[index];
                                final isHighlighted = _highlightSongId == song.id;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  color: isHighlighted
                                      ? colorScheme.primaryContainer.withValues(alpha: 0.5,
                                    )
                                      : Colors.transparent,
                                  child: SongListItem(
                                    song: song,
                                    trackNumber: index + 1,
                                    onTap: () {
                                      context.read<PlayerProvider>().playOnlinePlaylist(_displaySongs, index);
                                    },
                                    onMoreTap: () {},
                                  ),
                                );
                              },
                              childCount: _displaySongs.length),
                          ),
                          ),
                          // 搜索无结果
                          if (_isSearching && _displaySongs.isEmpty && _songs.isNotEmpty)
                            SliverToBoxAdapter(
                              child: AppEmptyState.inline(
                                icon: Icons.search_off,
                                title: '没有找到「$_searchQuery」相关的歌曲',
                              ),
                            ),
                          // 宿主已把悬浮播放器高度合入底部 padding，这里显式补成可滚动空间，
                          // 让专辑最后一首歌也能滚到悬浮条上方。
                          SliverToBoxAdapter(
                            child: Builder(builder: (inner) => SizedBox(
                              height: MediaQuery.paddingOf(inner).bottom,
                            )),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
      ),
    );
  }

  /// 专辑元数据一行（标签 + 值），用于发行时间 / 语言等详情展示。
  /// 样式与「专辑介绍」卡片内的标签行保持一致（labelLarge + onSurfaceVariant）。
  Widget _buildAlbumMetaRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const Gap(AppSpacing.sm),
        Text(
          '$label：$value',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context, ColorScheme colorScheme) {
    return AppEmptyState(
      icon: Icons.cloud_off,
      title: '加载失败',
      subtitle: _error ?? '未知错误',
      action: FilledButton.tonal(onPressed: _fetchAlbum, child: const Text('重试')),
    );
  }
}
