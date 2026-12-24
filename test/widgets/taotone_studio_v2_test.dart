import 'dart:ui' show SemanticsAction;

import 'package:dpad/dpad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:md3music/core/build_flags.dart';
import 'package:md3music/core/layout/responsive_layout.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/data/models/album.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/widgets/album_favorite_button.dart';
import 'package:md3music/widgets/playlist_cover_hero.dart';
import 'package:md3music/modules/discover/discover_page.dart';
import 'package:md3music/modules/settings/cached_audio_page.dart';
import 'package:md3music/modules/settings/settings_search_index.g.dart';
import 'package:md3music/modules/user/listen_stats_page.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:md3music/widgets/smart_artwork_image.dart';
import 'package:md3music/widgets/studio_motion/studio_floating_dock.dart';
import 'package:md3music/widgets/studio_motion/studio_glass.dart';
import 'package:md3music/widgets/taotone_discover_bento_strip.dart';

class _Recommendations extends ChangeNotifier implements KugouProvider {
  @override
  List<KugouSongDetail> get recommendSongs => const [
    KugouSongDetail(hash: 'a', songName: '晨光'),
    KugouSongDetail(hash: 'b', songName: '日落'),
    KugouSongDetail(hash: 'c', songName: '薄暮'),
    KugouSongDetail(hash: 'd', songName: '夜雨'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerProvider {
  List<Song>? queue;
  int? start;

  @override
  Future<void> playOnlinePlaylist(
    List<Song> songs,
    int startIndex, {
    String? playingSourcePlaylistId,
  }) async {
    queue = songs;
    start = startIndex;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('地板选择可从外观搜索，预设名称与别名一致', () {
    final item = kSettingsSearchIndex.singleWhere((e) => e.label == '背景地板颜色');
    final index = kSettingsSearchIndex.indexOf(item);
    expect(item.category, '外观');
    expect(item.subpage, '主题与配色');
    expect(kSettingsSearchIndex[index - 2].label, '配色风格');
    final design = kSettingsSearchIndex[index - 1];
    expect(design.label, '界面视觉风格');
    expect(design.subpage, item.subpage);
    expect(design.aliases.split(' '), containsAll(['唱片剧场', '流光玻璃', '原生', 'MD3']));
    expect(kSettingsSearchIndex[index + 1].label, '液态玻璃 UI（Beta）');
    for (final style in StudioCanvasStyle.values) {
      expect(item.aliases.split(' '), contains(style.label));
    }
  });

  test('纯色地板在浅色和深色中保持原色，浅色卡片有双层阴影', () {
    for (final (style, light, dark) in [
      (StudioCanvasStyle.pureWhite, 0xFFFFFFFF, 0xFF0A0C12),
      (StudioCanvasStyle.warmPaper, 0xFFFAF8F4, 0xFF121110),
      (StudioCanvasStyle.coolMist, 0xFFF4F7FC, 0xFF0C1018),
      (StudioCanvasStyle.softBlush, 0xFFFDF6F8, 0xFF140F13),
      (StudioCanvasStyle.mintFrost, 0xFFF4FAF7, 0xFF0C1411),
    ]) {
      final day = StudioGlassPalette.fromScheme(const ColorScheme.light(), style: style);
      final night = StudioGlassPalette.fromScheme(const ColorScheme.dark(), style: style);
      expect(day.canvasBase.toARGB32(), light);
      expect(night.canvasBase.toARGB32(), dark);
      expect(day.cardFillStrong, const Color(0xECFFFFFF));
      expect(day.border, Colors.black.withValues(alpha: .048));
      expect(day.cardShadows.map((s) => s.blurRadius), [26, 6]);
      expect(day.cardShadows, hasLength(2));
      expect(night.cardShadows, hasLength(1));
    }
  });

  test('地板默认为纯净白，恢复已保存的选择，未知值回退纯净白', () async {
    Future<ThemeProvider> restore() async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      await theme.windowsSettingsReady;
      await theme.amStylePlayerReady;
      return theme;
    }

    var theme = await restore();
    expect(theme.studioCanvasStyle, StudioCanvasStyle.pureWhite);
    for (final style in [StudioCanvasStyle.warmPaper, StudioCanvasStyle.followTheme]) {
      await theme.setStudioCanvasStyle(style);
      theme = await restore();
      expect(theme.studioCanvasStyle, style);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings_studio_canvas_style', 'unknown');
    expect((await restore()).studioCanvasStyle, StudioCanvasStyle.pureWhite);
  });

  for (final reduced in [false, true]) {
    testWidgets('绿色主题与封面取色不染白底，减弱动效 $reduced', (tester) async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      const green = Color(0xFF008853);
      const cover = Color(0xFFBA3758);
      await theme.setManualSeedColor(green);
      theme.setCoverSeedColor(cover);
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: theme,
        child: Consumer<ThemeProvider>(
          builder: (_, provider, child) => MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: ThemeData(
              colorScheme: ColorScheme.light(primary: provider.studioSeedColor),
            ),
            home: child,
          ),
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: const StudioGlassCanvas(),
          ),
        ),
      ));
      final canvas = find.byType(StudioGlassCanvas);
      Color floorColor() => tester.widget<ColoredBox>(
        find.descendant(of: canvas, matching: find.byType(ColoredBox)),
      ).color;
      expect(theme.studioSeedColor, green);
      expect(Theme.of(tester.element(canvas)).colorScheme.primary, green);
      expect(floorColor(), const Color(0xFFFFFFFF));
      await theme.setUseCoverSeedColor(true);
      await tester.pump();
      expect(theme.studioSeedColor, cover);
      expect(Theme.of(tester.element(canvas)).colorScheme.primary, cover);
      expect(floorColor(), const Color(0xFFFFFFFF));
      await theme.setStudioCanvasStyle(StudioCanvasStyle.warmPaper);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 210));
      const paper = Color(0xFFFAF8F4);
      if (!reduced) {
        expect(floorColor(), isNot(Colors.white));
        expect(floorColor(), isNot(paper));
        await tester.pump(const Duration(milliseconds: 210));
      }
      expect(floorColor().toARGB32(), paper.toARGB32());
      expect(theme.studioSeedColor, cover);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
    });
  }

  testWidgets('玻璃卡片关闭模糊只移除背景滤镜，保留渐变、镜边与阴影', (tester) async {
    for (final blur in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: StudioGlassCard(
          blur: blur, child: const SizedBox.square(dimension: 80),
        )),
      ));
      final card = find.byType(StudioGlassCard);
      expect(find.descendant(of: card, matching: find.byType(BackdropFilter)),
          blur ? findsOneWidget : findsNothing);
      final boxes = tester.widgetList<DecoratedBox>(
        find.descendant(of: card, matching: find.byType(DecoratedBox)),
      ).map((box) => box.decoration).whereType<BoxDecoration>();
      expect(boxes.any((box) => box.gradient is LinearGradient &&
          box.border?.dimensions.horizontal == 1.2), isTrue);
      expect(boxes.any((box) => box.boxShadow?.isNotEmpty == true), isTrue);
    }
  });

  for (final reduced in [false, true]) {
    testWidgets('分段指示器逐项居中并停止调帧，减弱动效 $reduced', (tester) async {
      var selected = 0;
      const labels = ['歌单', '专辑', '歌手'];
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(body: Center(child: StatefulBuilder(
            builder: (_, update) => StudioGlassPillTabs(
              labels: labels,
              selectedIndex: selected,
              onChanged: (i) => update(() => selected = i),
            ),
          ))),
        ),
      ));
      final indicator = find.descendant(
        of: find.byKey(const ValueKey('studio-pill-indicator')),
        matching: find.byType(DecoratedBox),
      );
      for (final i in [2, 1, 0]) {
        final label = find.text(labels[i]);
        await tester.tap(label);
        await tester.pump();
        expect(selected, i);
        if (!reduced) await tester.pumpAndSettle();
        expect(tester.getCenter(indicator).dx, closeTo(tester.getCenter(label).dx, .5));
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.binding.transientCallbackCount, 0);
      }
    });
  }

  testWidgets('玻璃圆钮保留提示、无障碍点击与禁用态', (tester) async {
    // testWidgets 默认启用语义，由测试框架负责释放。
    var clicks = 0;
    for (final enabled in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Center(child: StudioGlassCircleButton(
          icon: Icons.edit_outlined,
          tooltip: '编辑固定项',
          onPressed: enabled ? () => clicks++ : null,
        ))),
      ));
      expect(find.byTooltip('编辑固定项'), findsOneWidget);
      final button = find.byType(IconButton);
      final data = tester.getSemantics(button).getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), enabled);
      if (enabled) await tester.tap(button);
      await tester.pumpAndSettle();
      expect(clicks, 1);
    }
  });

  for (final mode in NavigationDestinationLabelBehavior.values) {
    for (final reduced in [false, true]) {
      testWidgets('悬浮导航 $mode，减弱动效 $reduced', (tester) async {
        var selected = 0;
        final hidden = mode == NavigationDestinationLabelBehavior.alwaysHide;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            bottomNavigationBar: MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduced,
                padding: const EdgeInsets.only(bottom: 24),
              ),
              child: StatefulBuilder(
                builder: (_, update) => StudioFloatingDock(
                  selectedIndex: selected,
                  labelBehavior: mode,
                  onDestinationSelected: (index) => update(() => selected = index),
                  destinations: const [
                    NavigationDestination(icon: Icon(Icons.home), label: '发现'),
                    NavigationDestination(icon: Icon(Icons.person), label: '我的'),
                  ],
                ),
              ),
            ),
          ),
        ));
        final pill = find.byKey(const ValueKey('studio-dock-indicator'));
        final before = tester.getCenter(pill).dx;
        expect(tester.getSize(find.byType(StudioFloatingDock)).height, hidden ? 82 : 92);
        expect(tester.getSize(pill).height, hidden ? 40 : 50);
        expect(tester.getSize(find.byType(StudioGlassCard)).height, hidden ? 52 : 62);
        expect(find.text('发现'), hidden ? findsNothing : findsOneWidget);
        expect(find.text('我的'), mode == NavigationDestinationLabelBehavior.alwaysShow
            ? findsOneWidget : findsNothing);
        await tester.tap(find.byIcon(Icons.person));
        await tester.pump();
        expect(selected, 1);
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 100));
          final mid = tester.getCenter(pill).dx;
          expect(mid, greaterThan(before));
          await tester.pump(const Duration(milliseconds: 160));
          expect(tester.getCenter(pill).dx, greaterThan(mid));
        }
        expect(tester.getCenter(pill).dx, greaterThan(before));
        expect(find.text('我的'), hidden ? findsNothing : findsOneWidget);
        if (mode == NavigationDestinationLabelBehavior.onlyShowSelected) {
          expect(find.text('发现'), findsNothing);
        }
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('滚动缓存开启时切换主题与 Studio，底栏和内容区同步调整', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await provider.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
    final shell = ResponsiveScaffold(
      scrollCollapseEnabled: true,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home), label: '发现'),
        NavigationDestination(icon: Icon(Icons.person), label: '我的'),
      ],
      railDestinations: const [
        NavigationRailDestination(icon: Icon(Icons.home), label: Text('发现')),
        NavigationRailDestination(icon: Icon(Icons.person), label: Text('我的')),
      ],
      drawerDestinations: const [],
      selectedIndex: 0,
      onDestinationSelected: (_) {},
      body: const SizedBox.expand(key: Key('body')),
    );
    Widget app(ThemeData theme) => ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(theme: theme, home: shell),
    );
    final dock = find.byType(StudioFloatingDock);
    final body = find.byKey(const Key('body'));
    await tester.pumpWidget(app(ThemeData.light()));
    await tester.pumpAndSettle();
    final height = tester.getSize(body).height;
    expect(dock, findsOneWidget);
    expect(tester.getSize(dock).height, 68);
    final before = tester.widget<NavigationBar>(find.byType(NavigationBar));
    await tester.pumpWidget(app(ThemeData.dark()));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(dock)).brightness, Brightness.dark);
    expect(identical(before, tester.widget<NavigationBar>(find.byType(NavigationBar))), isFalse);
    await provider.setTaoToneStudioEnabled(false);
    await tester.pumpAndSettle();
    expect(dock, findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.getSize(find.byType(NavigationBar)).height, 64);
    expect(tester.getSize(body).height, height + 4);
    await provider.setTaoToneStudioEnabled(true);
    await tester.pumpAndSettle();
    expect(dock, findsOneWidget);
    expect(tester.getSize(body).height, height);
    await tester.pumpWidget(app(ThemeData(
      navigationBarTheme: const NavigationBarThemeData(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
      ),
    )));
    await tester.pumpAndSettle();
    expect(tester.getSize(dock).height, 58);
    expect(tester.getSize(body).height, height + 10);
    await provider.setTaoToneStudioEnabled(false);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(NavigationBar)).height, 44);
    expect(tester.getSize(body).height, height + 24);
    expect(tester.binding.transientCallbackCount, 0);
  }, skip: kTvBuild);

  final host = MaterialApp(
    builder: kTvBuild ? Dpad.wrap(theme: const DpadThemeData()) : null,
    home: const Scaffold(
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: TaoToneDiscoverBentoStrip(),
      ),
    ),
  );

  for (final width in [320.0, 360.0, 1000.0]) {
    testWidgets('快捷岛在 $width 宽、未注入服务时可用且静止', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(host);
      await tester.pumpAndSettle();
      for (final label in ['每日漫游', '听歌档案', '离线微缓存', '专属歌单正在就位']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.getSize(find.byType(TaoToneDiscoverBentoStrip)).height, 132);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('快捷岛可打开每日推荐、本地档案与缓存页', (tester) async {
    await tester.pumpWidget(host);
    await tester.tap(find.text('每日漫游'));
    await tester.pumpAndSettle();
    expect(find.byType(DailyRecommendDetailPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('听歌档案'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListenStatsPage>(find.byType(ListenStatsPage)).initialSource,
        ListenStatsSource.local);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('离线微缓存'));
    await tester.pumpAndSettle();
    expect(find.byType(CachedAudioPage), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('每日漫游展示三张封面，从第一首播放完整队列', (tester) async {
    final player = _Player();
    addTearDown(player.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<KugouProvider>(create: (_) => _Recommendations()),
      ],
      child: host,
    ));
    expect(find.byType(SmartArtworkImage), findsNWidgets(3));
    await tester.tap(find.text('每日漫游'));
    await tester.pumpAndSettle();
    expect(player.start, 0);
    expect(player.queue?.map((s) => s.displayName), ['晨光', '日落', '薄暮', '夜雨']);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('羽化层覆盖安全区，点击穿透且静止时不调度帧', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(padding: EdgeInsets.only(top: 28)),
        child: Stack(children: [
          Positioned.fill(child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: () => taps++,
          )),
          const Positioned(top: 0, left: 0, right: 0, child: StudioTopFeatherScrim()),
          const Positioned(bottom: 0, left: 0, right: 0, child: StudioBottomFeatherScrim()),
        ]),
      ),
    ));
    for (final (type, height, alphas) in [
      (StudioTopFeatherScrim, 48.0, [.96, .72, 0.0]),
      (StudioBottomFeatherScrim, 88.0, [0.0, .82, .98]),
    ]) {
      final layer = find.byType(type);
      expect(tester.getSize(layer).height, height);
      final box = tester.widget<Container>(
        find.descendant(of: layer, matching: find.byType(Container)),
      );
      final gradient = (box.decoration! as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors, [for (final alpha in alphas) Colors.white.withValues(alpha: alpha)]);
      await tester.tapAt(tester.getCenter(layer));
    }
    expect(taps, 2);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('无封面和空白地址均显示音符占位', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: Row(children: [
        SmartArtworkImage(size: 44),
        SmartArtworkImage(size: 44, artworkUri: '  '),
      ]),
    )));
    expect(find.byIcon(Icons.music_note_rounded), findsNWidgets(2));
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 960.0]) {
    testWidgets('新碟画廊在 $width 宽时保持两列方封面及收藏操作', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      int? opened;
      final albums = List.generate(5, (i) => Album(
        id: 'id-$i', name: '专辑 $i 很长很长的专辑名称', artist: '歌手 $i', songCount: 9,
      ));
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: width, child: StudioAlbumGallery(
            albums: albums, onTap: (index) => opened = index,
          )),
        ),
      )));
      await tester.pumpAndSettle();
      final covers = find.byType(SmartArtworkImage);
      expect(covers, findsNWidgets(4));
      expect(find.byType(AlbumFavoriteButton), findsNWidgets(4));
      expect(tester.widget<PlaylistCoverHero>(find.byType(PlaylistCoverHero).first).tag,
          albumCoverHeroTag('id-0'));
      final a = tester.getRect(covers.first);
      final b = tester.getRect(covers.at(1));
      final c = tester.getRect(covers.at(2));
      expect(a.width, a.height);
      expect(a.top, b.top);
      expect(a.right, lessThan(b.left));
      expect(a.left, c.left);
      expect(a.bottom, lessThan(c.top));
      await tester.tap(covers.at(1));
      expect(opened, 1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.binding.transientCallbackCount, 0);
    });
  }

  testWidgets('每日画廊仅预览十二首，点最后一张从第十二首起播完整队列', (tester) async {
    final player = _Player();
    addTearDown(player.dispose);
    final songs = List.generate(30, (i) =>
        KugouSongDetail(hash: 'test-$i', songName: '推荐 $i').toSong());
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
      value: player,
      child: MaterialApp(
        home: Scaffold(body: StudioDailyGallery(songs: songs)),
      ),
    ));
    expect(tester.getSize(find.byType(StudioDailyGallery)).height, 214);
    expect(tester.widget<SmartArtworkImage>(find.byType(SmartArtworkImage).first).size, 152);
    await tester.drag(find.byType(ListView), const Offset(-2000, 0));
    await tester.pumpAndSettle();
    expect(find.text('推荐 12'), findsNothing);
    await tester.tap(find.text('推荐 11'));
    await tester.pumpAndSettle();
    expect(player.start, 11);
    expect(player.queue, same(songs));
    expect(tester.takeException(), isNull);
  });
}
