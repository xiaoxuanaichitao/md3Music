import 'dart:math' as math;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:md3music/widgets/smart_artwork_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:md3music/core/build_flags.dart';
import 'package:md3music/core/services/desktop_lyric_service.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/modules/player/mini_player.dart';
import 'package:md3music/providers/car_mode_provider.dart';
import 'package:md3music/providers/device_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/widgets/studio_motion/studio_motion.dart';

class _Player extends PlayerProvider {
  @override
  Song get currentSong => Song(
    id: '1',
    title: '夜空',
    artist: '桃音',
    album: '星河',
    duration: const Duration(seconds: 100),
  );
  @override
  Duration get duration => currentSong.duration;
  bool playing = false;
  @override
  bool get isPlaying => playing;
  void play(bool value) {
    playing = value;
    notifyListeners();
  }
}

void main() {
  setUp(() => DesktopLyricService.instance.cancelNativeSyncProbeForTesting());
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final songs = List.generate(
    8,
    (i) => Song(
      id: '$i',
      title: '第$i首很长很长的歌名',
      artist: '桃音',
      album: '唱片',
      duration: Duration.zero,
    ),
  );
  Widget narrow(Widget child, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(360, 800),
        disableAnimations: reduced,
      ),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 360,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  testWidgets('360dp 每日推荐扇形三封面与独立播放', (tester) async {
    var play = 0, open = 0;
    await tester.pumpWidget(
      narrow(
        StudioDailyFanHeroCard(
          songs: songs,
          onPlay: () => play++,
          onOpen: () => open++,
        ),
      ),
    );
    expect(find.byType(SmartArtworkImage), findsNWidgets(3));
    final transforms = tester.widgetList<Transform>(
      find.ancestor(
        of: find.byType(SmartArtworkImage),
        matching: find.byType(Transform),
      ),
    );
    final angles = transforms.map(
      (t) =>
          (math.atan2(t.transform.storage[1], t.transform.storage[0]) *
                  180 /
                  math.pi)
              .round(),
    );
    expect(angles, containsAll([-9, 6, -3]));
    await tester.tap(find.text('播放'));
    await tester.tap(find.text('每日推荐'));
    expect((play, open), (1, 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('私人漫游双渐隐、暂停与减弱动效停帧', (tester) async {
    var taps = 0;
    Widget card(bool playing, {bool reduced = false}) => narrow(
      StudioStationMeltHeroCard(
        song: songs.first,
        playing: playing,
        onPlay: () => taps++,
        onNext: () {},
        favorite: const Icon(Icons.favorite),
      ),
      reduced: reduced,
    );
    await tester.pumpWidget(card(false));
    final gradients = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>();
    expect(
      gradients.map((g) => g.stops),
      containsAll([
        equals([0, .36, .62, 1]),
        equals([.5, 1]),
      ]),
    );
    await tester.tap(find.text('漫游'));
    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.binding.hasScheduledFrame, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.tap(find.text('暂停'));
    expect(taps, 2);
    for (final child in [card(false), card(true, reduced: true)]) {
      await tester.pumpWidget(child);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('快速重温三列骰子换面、随机起播后停帧', (tester) async {
    const toast = MethodChannel('PonnamKarthik/fluttertoast');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(toast, (_) async => true);
    addTearDown(() => messenger.setMockMethodCallHandler(toast, null));
    final played = <int>[];
    await tester.pumpWidget(
      narrow(
        StudioSpeedDialGrid(songs: songs, onPlay: played.add, onMore: () {}),
      ),
    );
    final covers = find.byType(SmartArtworkImage);
    expect(covers, findsNWidgets(8));
    expect(
      tester.getTopLeft(covers.at(0)).dy,
      tester.getTopLeft(covers.at(2)).dy,
    );
    expect(
      tester.getTopLeft(covers.at(3)).dx,
      tester.getTopLeft(covers.at(0)).dx,
    );
    await tester.tap(covers.at(1));
    await tester.tap(find.bySemanticsLabel('随机播放，骰子 5 点'));
    await tester.pump();
    expect(played.first, 1);
    expect(played.length, 2);
    expect(played.last, inInclusiveRange(0, 7));
    await tester.pump(
      const Duration(seconds: 1),
    ); // Fluttertoast clears its debounce timer.
    expect(find.bySemanticsLabel('随机播放，骰子 5 点'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
  testWidgets('360dp 海报双操作、下载与收藏不溢出', (tester) async {
    final events = <String>[];
    await tester.pumpWidget(
      narrow(
        StudioCoverPoster(
          artwork: null,
          tag: 'test-poster',
          title: '很长的歌单名很长的歌单名很长的歌单名',
          subtitle: '32 首 · 桃音',
          onPlay: () => events.add('play'),
          onShuffle: () => events.add('shuffle'),
          onFavorite: () => events.add('like'),
          onDownload: () => events.add('download'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放全部'));
    await tester.tap(find.text('随机播放'));
    await tester.tap(find.byTooltip('批量下载歌曲'));
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(events, ['play', 'shuffle', 'download', 'like']);
    expect(tester.takeException(), isNull);
  });
  testWidgets('容量分段宽度与上限', (tester) async {
    await tester.pumpWidget(
      narrow(
        const StudioCacheStorageCard(
          audioBytes: 2 << 30,
          limitBytes: 5 << 30,
          imageBytes: 1 << 30,
          otherBytes: 1 << 29,
        ),
      ),
    );
    expect(find.text('2.00 GB'), findsOneWidget);
    expect(find.text('/ 5.0 GB 上限'), findsOneWidget);
    double width(String name) =>
        tester.getSize(find.byKey(ValueKey('cache-$name'))).width;
    expect(width('音频'), closeTo(width('图片') * 2, .01));
    expect(width('其他'), closeTo(width('图片') / 2, .01));
    expect(tester.takeException(), isNull);
  });
  testWidgets('自适应封面及海报分裂按钮颜色', (tester) async {
    await tester.pumpWidget(
      narrow(
        Column(
          children: [
            const SizedBox(
              width: 96,
              child: StudioOrganicCover(kind: StudioOrganicCoverKind.local),
            ),
            StudioExpressiveSplitActions(
              onPlayAll: () {},
              onShuffle: () {},
              primaryBackground: Colors.white,
              primaryForeground: Colors.black,
              secondaryBackground: Colors.white24,
              secondaryForeground: Colors.white,
            ),
          ],
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(StudioOrganicCover)),
      const Size.square(96),
    );
    final buttons = tester.widgetList<FilledButton>(find.byType(FilledButton));
    expect(buttons.map((b) => b.style!.backgroundColor!.resolve({})), [
      Colors.white,
      Colors.white24,
    ]);
    expect(buttons.map((b) => b.style!.foregroundColor!.resolve({})), [
      Colors.black,
      Colors.white,
    ]);
  });
  test('默认唱片剧场，保存流光玻璃，未知值回退', () async {
    Future<ThemeProvider> restore() async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      await theme.windowsSettingsReady;
      await theme.amStylePlayerReady;
      return theme;
    }

    final theme = await restore();
    expect(theme.studioDesignStyle, StudioDesignStyle.recordTheater);
    await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
    expect((await restore()).studioDesignStyle, StudioDesignStyle.dynamicGlass);
    await (await SharedPreferences.getInstance()).setString(
      'settings_studio_design_style',
      'future',
    );
    expect(
      (await restore()).studioDesignStyle,
      StudioDesignStyle.recordTheater,
    );
  });
  testWidgets('圆角、饼干、进度、六种封面、分裂操作及透明边缘', (tester) async {
    var taps = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const DecoratedBox(
                decoration: ShapeDecoration(
                  shape: ExpressiveSquircleBorder(
                    radius: 12,
                    side: BorderSide(),
                  ),
                  color: Colors.red,
                ),
                child: ClipPath(
                  clipper: ExpressiveCookieClipper(),
                  child: WavyCircularProgressRing(progress: .7, phase: 1),
                ),
              ),
              Row(
                children: [
                  for (final kind in StudioOrganicCoverKind.values)
                    StudioOrganicCover(kind: kind, size: 50),
                ],
              ),
              StudioExpressiveSplitActions(
                onPlayAll: () => taps++,
                onShuffle: () => taps++,
                trailing: IconButton.filled(
                  onPressed: () => taps++,
                  icon: const Icon(Icons.download),
                ),
              ),
              Expanded(
                child: StudioScrollEdgeFade(
                  child: ListView.builder(
                    controller: scroll,
                    itemExtent: 50,
                    itemCount: 50,
                    itemBuilder: (_, i) => Text('$i'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StudioOrganicCover), findsNWidgets(6));
    final mask = find.byType(ShaderMask);
    expect(tester.widget<ShaderMask>(mask).blendMode, BlendMode.dstIn);
    final before = tester.widget<ShaderMask>(mask);
    scroll.jumpTo(50);
    await tester.pumpAndSettle();
    expect(identical(tester.widget<ShaderMask>(mask), before), isFalse);
    await tester.tap(find.text('播放全部'));
    await tester.tap(find.text('随机播放'));
    await tester.tap(find.byIcon(Icons.download));
    await tester.pumpAndSettle();
    expect(taps, 3);
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final reduced in [true, false]) {
    testWidgets('五项导航仅展开选中项、搜索和识曲、切回 v7，减弱动效 $reduced', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      var selected = 0, search = 0, recognize = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: theme,
          child: MaterialApp(
            home: Scaffold(
              bottomNavigationBar: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: StatefulBuilder(
                  builder: (_, update) => StudioFloatingDock(
                    selectedIndex: selected,
                    onDestinationSelected: (i) => update(() => selected = i),
                    onSearchTap: () => search++,
                    onSearchLongPress: () => recognize++,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home),
                        label: '发现',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person),
                        label: '我的',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.favorite),
                        label: '收藏',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.album),
                        label: '音乐库',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings),
                        label: '设置',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('发现'), findsOneWidget);
      expect(find.text('我的'), findsNothing);
      expect(
        find.byKey(const ValueKey('studio-dock-indicator')),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.person));
      await tester.pumpAndSettle();
      expect(find.text('我的'), findsOneWidget);
      expect(find.text('发现'), findsNothing);
      final button = find.byIcon(Icons.search_rounded);
      await tester.tap(button);
      await tester.longPress(button);
      await tester.pumpAndSettle();
      expect(search, 1);
      expect(recognize, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(StudioGlassCard), findsOneWidget);
      expect(find.text('发现'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, skip: kTvBuild);
  }

  testWidgets('手机唱片胶囊播放旋转，暂停和减弱动态效果停止调度', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final player = _Player();
    addTearDown(player.dispose);
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    Widget app(bool reduced) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider(create: (_) => CarModeProvider()),
        ChangeNotifierProvider(create: (_) => DeviceProvider()),
      ],
      child: MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 740),
              disableAnimations: reduced,
            ),
            child: const MiniPlayerFrame(),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    final pill = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.decoration is ShapeDecoration &&
          (w.decoration as ShapeDecoration).shape is ExpressiveSquircleBorder,
    );
    expect(tester.getSize(pill).height, 64);
    expect(
      tester.getSize(
        find.byWidgetPredicate(
          (w) => w is ClipPath && w.clipper is ExpressiveCookieClipper,
        ),
      ),
      const Size.square(36),
    );
    final play = find.widgetWithIcon(IconButton, Icons.play_arrow_rounded);
    expect(tester.getSize(play), const Size.square(40));
    final cs = Theme.of(tester.element(play)).colorScheme;
    expect(
      tester.widget<IconButton>(play).style!.backgroundColor!.resolve({}),
      cs.primary,
    );
    player.positionNotifier.value = const Duration(seconds: 25);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<WavyCircularProgressRing>(
            find.byType(WavyCircularProgressRing),
          )
          .progress,
      .25,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    player.play(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    player.play(false);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    player.play(true);
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
    await tester.pumpAndSettle();
    expect(find.byType(WavyCircularProgressRing), findsNothing);
    expect(find.byType(StudioGlassCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, skip: kTvBuild);
}
