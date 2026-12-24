import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/data/models/album.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/data/repositories/settings_repository.dart';
import 'package:md3music/modules/discover/discover_page.dart';
import 'package:md3music/modules/discover/discover_sections.dart';
import 'package:md3music/modules/personal_fm/personal_fm_section.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/providers/tab_config_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:md3music/widgets/compact_album_grid.dart';
import 'package:md3music/widgets/studio_motion/studio_motion.dart';
import 'package:md3music/widgets/taotone_now_hero_card.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CachedDiscover extends KugouProvider {
  _CachedDiscover() : super(registerDeviceOnStart: false);

  @override
  bool get hasLoadedDiscoverData => true;

  @override
  bool get isLoggedIn => false;

  @override
  List<KugouSongDetail> get personalFmSongs => const [
    KugouSongDetail(hash: 'cached', songName: '缓存歌曲'),
  ];

  @override
  Future<void> getTopAlbum({int page = 1, bool forceRefresh = false}) async {}
}

class _ColdDiscover extends _CachedDiscover {
  int fmRequests = 0;
  final events = <String>[];

  @override
  bool get hasLoadedDiscoverData => false;

  @override
  List<KugouSongDetail> get personalFmSongs => const [];

  @override
  Future<bool> hydrateDiscoverSnapshot() async {
    events.add('disk');
    return false;
  }

  @override
  Future<void> getRecommendDaily({bool forceRefresh = false}) async {
    events.add('daily');
  }

  @override
  Future<void> getHomeDiscover({bool forceRefresh = false}) async {}

  @override
  Future<void> getNewSongs({bool forceRefresh = false}) async {}

  @override
  Future<void> getPersonalFm({
    String? mode,
    int? songPoolId,
    String? hash,
    String? songId,
    String? action,
    bool noCache = false,
    bool forceRefresh = false,
  }) async {
    fmRequests++;
  }
}

class _IdlePlayer extends ChangeNotifier implements PlayerProvider {
  @override
  Song? get currentSong => null;

  @override
  bool get isPlaying => false;

  @override
  List<Song> get playlist => const [];

  @override
  Future<void> Function()? onPlaylistEnd;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _layout(DiscoverSectionConfig config, VoidCallback onEdit, {Widget? status}) =>
    MaterialApp(home: Scaffold(body: CustomScrollView(slivers: [
      DiscoverSectionsSliver(
        config: config, onEdit: onEdit, status: status,
        sectionBuilder: (section) => SliverToBoxAdapter(child: SizedBox(
          key: ValueKey('cell-${section.name}'),
          height: section == DiscoverSection.personalFm ? 120 : 260,
          child: Text(section.label),
        )),
      ),
    ])));

Finder _cell(DiscoverSection section) => find.byKey(ValueKey('cell-${section.name}'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('顶部卡片默认只显示YesPlay，四种选择独立保存，未知值回退', () async {
    Future<ThemeProvider> restore() async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      await theme.windowsSettingsReady;
      await Future<void>.delayed(Duration.zero);
      return theme;
    }

    const key = 'settings_discover_top_card_mode';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_taotone_studio_enabled', false);
    var theme = await restore();
    expect(theme.discoverTopCardMode, DiscoverTopCardMode.studioOnly);
    for (final mode in [
      DiscoverTopCardMode.personalFmOnly,
      DiscoverTopCardMode.both,
      DiscoverTopCardMode.none,
      DiscoverTopCardMode.studioOnly,
    ]) {
      await theme.setDiscoverTopCardMode(mode);
      expect(prefs.getString(key), mode.name);
      theme = await restore();
      expect(theme.discoverTopCardMode, mode);
      expect(theme.taoToneStudioEnabled, isFalse);
    }
    await prefs.setString(key, 'unknown');
    expect((await restore()).discoverTopCardMode, DiscoverTopCardMode.studioOnly);
  });

  test('仅私人 FM 临时置顶并恢复隐藏模块，全部沿用原排序与显隐', () {
    const fm = DiscoverSection.personalFm;
    final reordered = const DiscoverSectionConfig().reorder(0, 3);
    final hidden = reordered.toggle(fm).toggle(DiscoverSection.newAlbums);
    expect(reordered.forTopCardMode(DiscoverTopCardMode.both).visible[2], fm);
    expect(hidden.forTopCardMode(DiscoverTopCardMode.personalFmOnly).visible,
        [fm, ...hidden.visible]);
    expect(hidden.forTopCardMode(DiscoverTopCardMode.both).visible, hidden.visible);
    expect(hidden.hidden, {fm, DiscoverSection.newAlbums});
    for (final mode in [DiscoverTopCardMode.studioOnly, DiscoverTopCardMode.none]) {
      expect(reordered.forTopCardMode(mode).visible, reordered.visible.where((s) => s != fm));
    }
  });

  testWidgets('管理面板与顶栏共用顶部卡片选择，不改写模块配置', (tester) async {
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: theme,
      child: MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: const [DiscoverTopCardPicker(compact: true)]),
          body: DiscoverSectionManager(
            config: const DiscoverSectionConfig(),
            onChanged: (_) => fail('切换顶部卡片不应改写模块'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final pickers = find.byType(DiscoverTopCardPicker);
    expect(pickers, findsNWidgets(2));
    for (final (entry, mode) in [
      (pickers.last, DiscoverTopCardMode.none),
      (pickers.first, DiscoverTopCardMode.both),
    ]) {
      await tester.tap(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.text(mode.label));
      await tester.pumpAndSettle();
      expect(theme.discoverTopCardMode, mode);
      expect(find.text(mode.label), findsNWidgets(2));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('冷启动先读快照，隐藏的 FM 仅在显示时加载', (tester) async {
    final theme = ThemeProvider();
    await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
    final provider = _ColdDiscover();
    addTearDown(theme.dispose);
    addTearDown(provider.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider(create: (_) => TabConfigProvider()),
        ChangeNotifierProvider<KugouProvider>.value(value: provider),
        ChangeNotifierProvider<PlayerProvider>(create: (_) => _IdlePlayer()),
      ],
      child: const MaterialApp(home: DiscoverPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(provider.events, ['disk', 'daily']);
    expect(provider.fmRequests, 0);
    await theme.setDiscoverTopCardMode(DiscoverTopCardMode.personalFmOnly);
    await tester.pump();
    await tester.pump();
    expect(provider.fmRequests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('发现页四种模式即时切换，关闭柔光剧场后仍能单独显示 FM', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'discover_last_date',
      DateTime.now().toIso8601String().split('T').first,
    );
    final theme = ThemeProvider();
    await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
    addTearDown(theme.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider(create: (_) => TabConfigProvider()),
        ChangeNotifierProvider<KugouProvider>(create: (_) => _CachedDiscover()),
        ChangeNotifierProvider<PlayerProvider>(create: (_) => _IdlePlayer()),
      ],
      child: const MaterialApp(home: DiscoverPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final studio = find.byType(TaoToneNowHeroCard);
    expect(find.byType(StudioTopFeatherScrim), findsOneWidget);
    expect(find.ancestor(
      of: find.byType(StudioMasthead), matching: find.byType(SliverToBoxAdapter),
    ), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first).appBar, isNull);
    final fm = find.byType(PersonalFmSection);
    expect(studio, findsOneWidget);
    expect(fm, findsNothing);
    for (final (mode, hasStudio, hasFm) in [
      (DiscoverTopCardMode.personalFmOnly, false, true),
      (DiscoverTopCardMode.both, true, true),
      (DiscoverTopCardMode.none, false, false),
      (DiscoverTopCardMode.studioOnly, true, false),
    ]) {
      await theme.setDiscoverTopCardMode(mode);
      await tester.pump();
      expect(studio, hasStudio ? findsOneWidget : findsNothing);
      expect(fm, hasFm ? findsOneWidget : findsNothing);
      expect(find.byType(DiscoverTopCardPicker), findsOneWidget);
    }
    await theme.setStudioDesignStyle(StudioDesignStyle.recordTheater);
    for (final mode in DiscoverTopCardMode.values) {
      await theme.setDiscoverTopCardMode(mode);
      await tester.pump();
      expect(find.byType(StudioDailyFanHeroCard), mode.includesStudio ? findsOneWidget : findsNothing);
      expect(fm, mode == DiscoverTopCardMode.none ? findsNothing : findsOneWidget);
      expect(find.byType(StudioStationMeltHeroCard), mode == DiscoverTopCardMode.none ? findsNothing : findsOneWidget);
      expect(find.byType(StudioScrollEdgeFade), findsOneWidget);
      expect(studio, findsNothing);
    }
    await theme.setTaoToneStudioEnabled(false);
    await theme.setDiscoverTopCardMode(DiscoverTopCardMode.both);
    await tester.pump();
    expect(studio, findsNothing);
    expect(find.byType(StudioTopFeatherScrim), findsNothing);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first).appBar, isNotNull);
    expect(fm, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('默认五个区块全显示，顺序为 FM/每日/新歌/新碟/刷歌；与 Tab 配置隔离', () async {
    final config = await DiscoverSectionConfig.load();
    expect(config.visible, DiscoverSection.values);
    expect(config.order, [
      DiscoverSection.personalFm,
      DiscoverSection.daily,
      DiscoverSection.newSongs,
      DiscoverSection.newAlbums,
      DiscoverSection.homeDiscover,
    ]);
    await config.toggle(DiscoverSection.newSongs).save();
    final restored = await DiscoverSectionConfig.load();
    expect(restored.hidden, {DiscoverSection.newSongs});
    expect((await SharedPreferences.getInstance()).getKeys(), {DiscoverSectionConfig.preferenceKey});
  });

  test('发现页管理弹层跟随内容高度并受屏幕高度限制', () {
    expect(discoverSectionManagerSheetHeight(720), 440);
    expect(discoverSectionManagerSheetHeight(300), 255);
  });

  test('发现页新碟预览显示四张，其它紧凑专辑网格仍默认为六张', () {
    const albums = <Album>[];
    final discoverPreview = CompactAlbumGrid(
      albums: albums, onTap: (_) {}, regionKey: 'discover-preview', maxItems: 4,
    );
    final defaultGrid = CompactAlbumGrid(
      albums: albums, onTap: (_) {}, regionKey: 'default-preview',
    );
    expect(discoverPreview.maxItems, 4);
    expect(defaultGrid.maxItems, 6);
  });

  test('上下拖动语义正确，顺序与开关作为同一快照跨重载保留', () async {
    var config = const DiscoverSectionConfig(hidden: {});
    config = config.reorder(3, 1).toggle(DiscoverSection.daily);
    await config.save();
    final loaded = await DiscoverSectionConfig.load();
    expect(loaded.order[1], DiscoverSection.newAlbums);
    expect(loaded.hidden, {DiscoverSection.daily});
    final movedDown = loaded.reorder(1, 5);
    expect(movedDown.order.last, DiscoverSection.newAlbums);
    expect(movedDown.reorder(-1, 0), same(movedDown));
    expect(movedDown.reorder(0, 6), same(movedDown));
  });

  test('旧配置去重、忽略无效 ID，并将新碟等缺失区块补到末尾', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(DiscoverSectionConfig.preferenceKey, jsonEncode({
      'order': ['newSongs', 'deleted', 'newSongs', 'daily'],
      'hidden': ['deleted', 'daily'],
    }));
    final config = await DiscoverSectionConfig.load();
    expect(config.order.take(2), [DiscoverSection.newSongs, DiscoverSection.daily]);
    expect(config.order.toSet(), DiscoverSection.values.toSet());
    expect(config.order.length, 5);
    expect(config.hidden, {DiscoverSection.daily});
    await prefs.setString(DiscoverSectionConfig.preferenceKey, '{bad json');
    expect((await DiscoverSectionConfig.load()).visible, DiscoverSection.values);
  });

  test('还原所有设置清除发现页配置但保留登录状态', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await const DiscoverSectionConfig(hidden: {DiscoverSection.daily}).save();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kugou_current_userid', 'fixture-user');
    await prefs.setString('settings_discover_top_card_mode', 'both');
    await SettingsRepository().resetAllSettingsToDefaults();
    expect(prefs.containsKey('settings_discover_top_card_mode'), isFalse);
    expect(prefs.containsKey(DiscoverSectionConfig.preferenceKey), isFalse);
    expect(prefs.getString('kugou_current_userid'), 'fixture-user');
    expect((await DiscoverSectionConfig.load()).visible, DiscoverSection.values);
  });

  testWidgets('宽屏保持 FM 整行，四块内容左右等宽配对；编辑只在页尾出现', (tester) async {
    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var edits = 0;
    await tester.pumpWidget(_layout(const DiscoverSectionConfig(hidden: {}), () => edits++));
    await tester.pumpAndSettle();
    final daily = tester.getRect(_cell(DiscoverSection.daily));
    final home = tester.getRect(_cell(DiscoverSection.homeDiscover));
    final songs = tester.getRect(_cell(DiscoverSection.newSongs));
    final albums = tester.getRect(_cell(DiscoverSection.newAlbums));
    expect(tester.getSize(_cell(DiscoverSection.personalFm)).width, 1200);
    expect(daily.width, 600);
    expect(home.width, 600);
    // 新默认顺序 FM/每日/新歌/新碟/刷歌 → 左右配对为
    // (每日, 新歌) 与 (新碟, 刷歌)
    expect(daily.top, songs.top);
    expect(albums.top, home.top);
    expect(songs.width, albums.width);
    expect(songs.left, 600);
    expect(home.left, 600);
    final edit = find.byKey(const ValueKey('discover-edit'));
    expect(edit.hitTestable(), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(edit.hitTestable(), findsOneWidget);
    await tester.tap(edit);
    expect(edits, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏单列，隐藏后不留空位；FM 换位仍占整行', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final config = const DiscoverSectionConfig(hidden: {}).reorder(0, 5).toggle(DiscoverSection.homeDiscover);
    await tester.pumpWidget(_layout(config, () {}));
    await tester.pumpAndSettle();
    expect(_cell(DiscoverSection.homeDiscover), findsNothing);
    expect(tester.getSize(_cell(DiscoverSection.daily)).width, 390);
    expect(tester.getRect(_cell(DiscoverSection.newSongs)).top,
        greaterThan(tester.getRect(_cell(DiscoverSection.daily)).top));
    expect(tester.getSize(_cell(DiscoverSection.personalFm)).width, 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全部关闭或加载失败仍能进入编辑，不会锁死布局', (tester) async {
    await tester.pumpWidget(_layout(
      DiscoverSectionConfig(hidden: DiscoverSection.values.toSet()), () {},
      status: const Text('加载中'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('加载中'), findsNothing);
    expect(find.byKey(const ValueKey('discover-edit')).hitTestable(), findsOneWidget);
    await tester.pumpWidget(_layout(const DiscoverSectionConfig(), () {}, status: const Text('网络错误')));
    await tester.pumpAndSettle();
    expect(find.text('网络错误'), findsOneWidget);
    expect(find.byKey(const ValueKey('discover-edit')).hitTestable(), findsOneWidget);
  });

  testWidgets('管理面板沿用 M3E 排序与开关，立即保存；重置恢复截图默认开关', (tester) async {
    var config = const DiscoverSectionConfig(hidden: {});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DiscoverSectionManager(
      config: config,
      onChanged: (next) async { config = next; await next.save(); },
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(M3EReorderableDismissibleList), findsOneWidget);
    final albumRow = find.byKey(const ValueKey('discover-manager-newAlbums'));
    await tester.tap(find.descendant(of: albumRow, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect((await DiscoverSectionConfig.load()).hidden, {DiscoverSection.newAlbums});
    final list = tester.widget<M3EReorderableDismissibleList>(find.byType(M3EReorderableDismissibleList));
    list.onReorder(3, 1);
    await tester.pumpAndSettle();
    expect((await DiscoverSectionConfig.load()).order[1], DiscoverSection.newAlbums);
    expect(config.hidden, {DiscoverSection.newAlbums});
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(config.visible, DiscoverSection.values);
    expect((await DiscoverSectionConfig.load()).visible, DiscoverSection.values);
    expect(tester.takeException(), isNull);
  });
}
