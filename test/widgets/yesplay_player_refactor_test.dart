import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/platform_capabilities.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/data/repositories/history_repository.dart';
import 'package:md3music/modules/player/comments_view.dart';
import 'package:md3music/modules/player/full_player_route.dart';
import 'package:md3music/modules/player/full_player_yesplay.dart';
import 'package:md3music/modules/settings/settings_search_index.g.dart';
import 'package:md3music/providers/car_mode_provider.dart';
import 'package:md3music/providers/comment_display_provider.dart';
import 'package:md3music/providers/device_provider.dart';
import 'package:md3music/providers/favorites_provider.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/providers/listen_together_provider.dart';
import 'package:md3music/providers/local_favorites_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:md3music/widgets/studio_motion/studio_yesplay_desktop_chrome.dart';
import 'package:md3music/widgets/yesplay_lyric_preferences.dart';
import 'package:md3music/widgets/yesplay_lyric_preferences_panel.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/controlled_audio_service.dart';

Song _song() => Song(
  id: 'yesplay-refactor-song',
  title: 'YesPlay Theater Track Title',
  artist: 'YesPlay Artist',
  album: 'YesPlay Album',
  duration: const Duration(minutes: 4),
  url: 'https://audio.invalid/track.mp3',
  isOnline: true,
);

Song _secondSong() => Song(
  id: 'yesplay-refactor-song-2',
  title: 'Second Queue Symphony',
  artist: 'Second Artist',
  album: 'Midnight Wide Album',
  duration: const Duration(minutes: 3, seconds: 25),
  url: 'https://audio.invalid/track2.mp3',
  isOnline: true,
);

class _FakeLyricProvider extends KugouProvider {
  _FakeLyricProvider() : super(registerDeviceOnStart: false);

  final requests = <Completer<KugouLyric?>>[];

  @override
  Future<KugouCommentList?> getComments(
    String hash, {
    String? albumAudioId,
    int page = 1,
  }) async => const KugouCommentList(hotComments: []);

  @override
  Future<KugouLyric?> getLyric(
    String hash, {
    String? songName,
    String fmt = 'lrc',
    String? localIdentity,
    bool forceRefresh = false,
    void Function(KugouLyric lyric)? onProgress,
  }) {
    final c = Completer<KugouLyric?>();
    requests.add(c);
    return c.future;
  }
}

void _mockPlatformChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const services.MethodChannel('md3music/window_tray'),
    (_) async => false,
  );
  messenger.setMockStreamHandler(
    const services.EventChannel(
      'dev.fluttercommunity.plus/connectivity_status',
    ),
    MockStreamHandler.inline(
      onListen: (_, events) => events.success(<String>['wifi']),
    ),
  );
  messenger.setMockMethodCallHandler(
    const services.MethodChannel('com.md3music.md3music/home_widget'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(
    services.SystemChannels.platform,
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(
    const services.MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => switch (call.method) {
      'getTemporaryDirectory' ||
      'getApplicationSupportDirectory' ||
      'getApplicationDocumentsDirectory' ||
      'getDownloadsDirectory' => Directory.systemTemp.path,
      _ => null,
    },
  );
}

Widget _host(
  PlayerProvider player,
  KugouProvider kugou,
  Widget page, {
  bool disableAnimations = true,
  double textScale = 1.0,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<PlayerProvider>.value(value: player),
    ChangeNotifierProvider<KugouProvider>.value(value: kugou),
    ChangeNotifierProvider(create: (_) => DeviceProvider()),
    ChangeNotifierProvider(create: (_) => ThemeProvider()),
    ChangeNotifierProvider(
      create: (_) => FavoritesProvider(syncOnStart: false),
    ),
    ChangeNotifierProvider(create: (_) => LocalFavoritesProvider()),
    ChangeNotifierProvider(create: (_) => CommentDisplayProvider()),
    ChangeNotifierProvider(create: (_) => ListenTogetherProvider()),
  ],
  child: MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: page,
      ),
    ),
  ),
);

const _sampleLyric = KugouLyric(
  content:
      '[00:00.00]第一行高亮主歌词\n'
      '[00:05.00]第二行普通主歌词\n'
      '[00:10.00]第三行普通主歌词',
  translatedContent:
      '[00:00.00]First line translation\n'
      '[00:05.00]Second line translation\n'
      '[00:10.00]Third line translation',
  romaContent:
      '[00:00.00]Di yi hang roma\n'
      '[00:05.00]Di er hang roma\n'
      '[00:10.00]Di san hang roma',
);

Future<void> _runYesPlayTest(
  WidgetTester tester, {
  required Size viewport,
  bool dockMode = false,
  bool disableAnimations = true,
  double textScale = 1.0,
  List<Song>? playlist,
  Future<void> Function()? beforePump,
  required Future<void> Function(
    PlayerProvider player,
    _FakeLyricProvider kugou,
  ) body,
}) async {
  final originalTabIndex = playerTabIndex.value;
  playerTabIndex.value = 1;
  addTearDown(() => playerTabIndex.value = originalTabIndex);

  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  await YesPlayLyricPreferences.instance.reset();
  await YesPlayLyricPreferences.instance.reloadForTest();
  if (beforePump != null) await beforePump();

  _mockPlatformChannels();
  final audio = ControlledAudioService();
  AudioServiceLoader.setTestOverride(() async => audio);
  final kugou = _FakeLyricProvider();
  PlayerProvider? player;
  final tracks = playlist ?? [_song()];

  try {
    await tester.runAsync(() async {
      final activePlayer = PlayerProvider();
      player = activePlayer;
      await activePlayer.audioReady.timeout(const Duration(seconds: 10));
      final load = activePlayer.playPlaylist(tracks, 0);
      await audio.waitForPlaylistLoads(1);
      await audio.completeSourceLoad(0);
      await load;
    });

    await tester.pumpWidget(
      _host(
        player!,
        kugou,
        YesPlayPlayerPage(dockMode: dockMode),
        disableAnimations: disableAnimations,
        textScale: textScale,
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    if (kugou.requests.isNotEmpty) {
      kugou.requests.last.complete(_sampleLyric);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(tester.takeException(), isNull);
    await body(player!, kugou);
    expect(tester.takeException(), isNull);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    player?.dispose();
    kugou.dispose();
    await tester.runAsync(() => HistoryRepository().flush());
    await audio.dispose();
    AudioServiceLoader.setTestOverride(null);
    await YesPlayLyricPreferences.instance.reset();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('YesPlayLyricPreferencesPanel 面板交互与主题兼容', () {
    for (final (label, themeData, darkSurface, viewport) in [
      (
        '宽屏暗色浮层',
        ThemeData.dark(useMaterial3: true),
        true,
        const Size(1440, 900),
      ),
      (
        '窄屏亮色设置页浮层',
        ThemeData.light(useMaterial3: true),
        false,
        const Size(390, 844),
      ),
    ]) {
      testWidgets('$label 弹出交互、副行禁用与重置无异常', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues(<String, Object>{});
        await YesPlayLyricPreferences.instance.reset();
        await YesPlayLyricPreferences.instance.reloadForTest();

        await tester.pumpWidget(
          MaterialApp(
            theme: themeData,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () => showYesPlayLyricPreferencesSheet(
                      context,
                      darkSurface: darkSurface,
                    ),
                    child: const Text('打开面板'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('打开面板'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(YesPlayLyricPreferencesPanel), findsOneWidget);
        expect(find.text('歌词显示（YesPlay）'), findsOneWidget);

        final prefs = YesPlayLyricPreferences.instance;
        expect(find.text('${prefs.fontSize.round()} px'), findsOneWidget);
        expect(find.text('1.35 ×'), findsOneWidget);
        expect(find.text('特粗'), findsOneWidget);

        // 切换对齐为居中（M3EToggleButtonGroup 内部可能含辅助布局副本，取首项）
        await tester.tap(find.text('居中').first);
        await tester.pumpAndSettle();
        expect(prefs.alignment, YesPlayLyricAlignment.center);

        // 切换副行内容为罗马音
        await tester.tap(find.text('罗马音').first);
        await tester.pumpAndSettle();
        expect(prefs.displayMode, YesPlayLyricDisplayMode.roma);

        // 关闭副行开关后，副行模式不可再点击修改
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(prefs.showAuxiliary, isFalse);

        await tester.tap(find.text('翻译').first, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(prefs.displayMode, YesPlayLyricDisplayMode.roma);

        // 修改字号/字重后文案实时刷新
        await prefs.setFontSize(54.0);
        await prefs.setFontWeight(900);
        await tester.pump();
        expect(find.text('54 px'), findsOneWidget);
        expect(find.text('黑体'), findsOneWidget);

        // 点击重置恢复默认
        await tester.tap(find.text('重置'));
        await tester.pumpAndSettle();
        expect(
          prefs.fontSize,
          YesPlayLyricPreferences.defaultFontSizeForCurrentPlatform,
        );
        expect(prefs.alignment, YesPlayLyricAlignment.left);
        expect(prefs.showAuxiliary, isTrue);
        expect(prefs.displayMode, YesPlayLyricDisplayMode.translation);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('YesPlayPlayerPage 多分辨率无溢出与宽屏去锁死', () {
    for (final (name, viewport, textScale, fontSize) in [
      ('1920x1080 宽屏默认字号', const Size(1920, 1080), 1.0, 44.0),
      ('1920x1080 宽屏最大字号 72px', const Size(1920, 1080), 1.0, 72.0),
      ('1440x900 宽屏', const Size(1440, 900), 1.0, 54.0),
      ('900x700 中宽屏', const Size(900, 700), 1.0, 44.0),
      ('900x420 桌面窄高窗', const Size(900, 420), 1.3, 44.0),
      ('390x844 竖屏', const Size(390, 844), 1.0, 36.0),
      ('390x844 竖屏大字体缩放', const Size(390, 844), 1.4, 44.0),
      ('320x640 极窄竖屏', const Size(320, 640), 1.0, 30.0),
    ]) {
      testWidgets('$name 渲染无异常且无 RenderFlex overflow', (tester) async {
        await _runYesPlayTest(
          tester,
          viewport: viewport,
          textScale: textScale,
          beforePump: () => YesPlayLyricPreferences.instance.setFontSize(
            fontSize,
          ),
          body: (player, kugou) async {
            expect(find.text('第一行高亮主歌词'), findsOneWidget);
            expect(find.byKey(const ValueKey('yesplay-progress')), findsOneWidget);
            expect(find.byKey(const ValueKey('yesplay-pager')), findsOneWidget);
            expect(
              find.byKey(const ValueKey('yesplay-lyric-settings-btn')),
              findsOneWidget,
            );

            // 验证快捷按钮与分页圆点实际点击热区互不重叠
            final quickRect = tester.getRect(
              find.byKey(const ValueKey('yesplay-lyric-settings-btn')),
            );
            final dotFinders = find.descendant(
              of: find.byKey(const ValueKey('yesplay-pager-dots')),
              matching: find.byType(GestureDetector),
            );
            expect(dotFinders, findsAtLeastNWidgets(2));
            for (final dotElement in dotFinders.evaluate()) {
              final dotRect = tester.getRect(find.byElementPredicate((e) => e == dotElement));
              expect(quickRect.overlaps(dotRect), isFalse);
            }

            // 竖屏下进一步测试点击歌词进入展开态无溢出
            if (viewport.width < 760) {
              await tester.tap(find.text('第一行高亮主歌词'));
              await tester.pump();
              expect(find.byKey(const ValueKey('yesplay-mini')), findsOneWidget);
            }
          },
        );
      });
    }

    testWidgets('1920x1080 与 1440x900 宽屏主内容突破 1180px 上限且歌词区充分舒展', (
      tester,
    ) async {
      for (final viewport in const [Size(1920, 1080), Size(1440, 900)]) {
        await _runYesPlayTest(
          tester,
          viewport: viewport,
          body: (player, kugou) async {
            final deckRect = tester.getRect(
              find.byKey(const ValueKey('yesplay-deck')),
            );
            final pagerRect = tester.getRect(
              find.byKey(const ValueKey('yesplay-pager')),
            );
            final contentSpan = pagerRect.right - deckRect.left;

            // 彻底打破旧的 1180px 锁死，实际主内容跨度明显大于 1180px
            expect(
              contentSpan,
              greaterThan(1280.0),
              reason: 'viewport=${viewport.width}x${viewport.height} 内容宽度不应再锁死在 1180px',
            );
            // 右栏歌词区获得充分宽度（64% 主内容宽）
            expect(
              pagerRect.width,
              greaterThan(viewport.width >= 1900 ? 960.0 : 800.0),
            );
            // 底部进度条及快捷按钮同样舒展至外缘对齐
            final quickRect = tester.getRect(
              find.byKey(const ValueKey('yesplay-lyric-settings-btn')),
            );
            expect(quickRect.right, closeTo(pagerRect.right, 2.0));
          },
        );
      }
    });
  });

  group('YesPlay 歌词实时偏好联动与双入口', () {
    testWidgets('歌词字号、行距、字重、对齐、译文/罗马音随偏好实时更新', (tester) async {
      await _runYesPlayTest(
        tester,
        viewport: const Size(1440, 900),
        // 开启真实动画开关，验证偏好拖动时无延迟即时生效
        disableAnimations: false,
        body: (player, kugou) async {
          final prefs = YesPlayLyricPreferences.instance;
          Text activeText() => tester.widget<Text>(find.text('第一行高亮主歌词'));
          Text idleText() => tester.widget<Text>(find.text('第二行普通主歌词'));

          expect(
            activeText().style?.fontSize,
            prefs.activeFontSizeFor(wide: true, preview: false),
          );
          expect(activeText().style?.fontWeight, FontWeight.w800);
          expect(activeText().textAlign, TextAlign.start);
          expect(find.text('First line translation'), findsOneWidget);
          expect(find.text('Di yi hang roma'), findsNothing);

          // 调大到 54px：立即同步
          await prefs.setFontSize(54.0);
          await tester.pump();
          expect(activeText().style?.fontSize, 54.0);
          expect(
            idleText().style?.fontSize,
            closeTo(prefs.idleFontSizeFor(wide: true, preview: false), 1e-6),
          );

          // 调整行距、字重、对齐
          await prefs.setLineSpacing(1.85);
          await prefs.setFontWeight(900);
          await prefs.setAlignment(YesPlayLyricAlignment.center);
          await tester.pump();
          expect(activeText().style?.height, 1.85);
          expect(activeText().style?.fontWeight, FontWeight.w900);
          expect(idleText().style?.fontWeight, FontWeight.w700);
          expect(activeText().textAlign, TextAlign.center);

          // 切换罗马音
          await prefs.setDisplayMode(YesPlayLyricDisplayMode.roma);
          await tester.pump();
          expect(find.text('Di yi hang roma'), findsOneWidget);
          expect(find.text('First line translation'), findsNothing);

          // 关闭副行
          await prefs.setShowAuxiliary(false);
          await tester.pump();
          expect(find.text('Di yi hang roma'), findsNothing);
          expect(find.text('First line translation'), findsNothing);
        },
      );
    });

    testWidgets('一键快捷入口与更多菜单均可打开面板并实时调参，且不遮挡 Windows 标题栏', (
      tester,
    ) async {
      await _runYesPlayTest(
        tester,
        viewport: const Size(1440, 900),
        dockMode: false,
        body: (player, kugou) async {
          final quickBtn = find.byKey(
            const ValueKey('yesplay-lyric-settings-btn'),
          );
          expect(quickBtn, findsOneWidget);

          if (isWindowsDesktop) {
            final captionClose = find.byKey(
              const ValueKey('player_window_close_button'),
            );
            if (captionClose.evaluate().isNotEmpty) {
              expect(
                tester.getRect(quickBtn).top,
                greaterThanOrEqualTo(tester.getRect(captionClose).bottom),
                reason: '快捷歌词设置按钮不得遮挡 Windows 标题栏按钮',
              );
            }
          }

          // 1) 一键快捷入口打开设置面板并交互
          await tester.tap(quickBtn);
          await tester.pumpAndSettle();
          expect(find.byType(YesPlayLyricPreferencesPanel), findsOneWidget);

          await tester.tap(find.text('居中').first);
          await tester.pumpAndSettle();
          expect(
            tester.widget<Text>(find.text('第一行高亮主歌词')).textAlign,
            TextAlign.center,
          );

          // 点击蒙层外侧关闭
          await tester.tapAt(const Offset(40, 40));
          await tester.pumpAndSettle();
          expect(find.byType(YesPlayLyricPreferencesPanel), findsNothing);

          // 切到队列页时快捷入口自动隐藏，切回歌词页恢复
          await tester.tap(find.bySemanticsLabel('队列'));
          await tester.pumpAndSettle();
          expect(quickBtn, findsNothing);

          await tester.tap(find.bySemanticsLabel('正在播放'));
          await tester.pumpAndSettle();
          expect(quickBtn, findsOneWidget);

          // 2) 底部更多菜单顶部「歌词显示设置」入口打开面板并重置
          await tester.tap(find.byTooltip('更多操作'));
          await tester.pumpAndSettle();
          expect(find.text('歌词显示设置'), findsOneWidget);

          await tester.tap(find.text('歌词显示设置'));
          await tester.pumpAndSettle();
          expect(find.byType(YesPlayLyricPreferencesPanel), findsOneWidget);

          await tester.tap(find.text('重置'));
          await tester.pumpAndSettle();
          expect(
            YesPlayLyricPreferences.instance.alignment,
            YesPlayLyricAlignment.left,
          );
          expect(
            tester.widget<Text>(find.text('第一行高亮主歌词')).textAlign,
            TextAlign.start,
          );
        },
      );
    });

    testWidgets('竖屏 390x844 一键快捷入口可弹出面板并正常交互，且设置搜索索引条目一致', (
      tester,
    ) async {
      // 验证设置页搜索索引已同步收录「YesPlay 歌词显示设置」
      final hits = kSettingsSearchIndex
          .where((e) => e.label == 'YesPlay 歌词显示设置')
          .toList();
      expect(hits, hasLength(1));
      expect(hits.single.category, '播放页样式');
      expect(hits.single.subpage, '');
      expect(hits.single.aliases, contains('YesPlay'));
      expect(hits.single.aliases, contains('字号'));

      await _runYesPlayTest(
        tester,
        viewport: const Size(390, 844),
        body: (player, kugou) async {
          await tester.tap(
            find.byKey(const ValueKey('yesplay-lyric-settings-btn')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(YesPlayLyricPreferencesPanel), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('居中').first);
          await tester.pumpAndSettle();
          expect(
            YesPlayLyricPreferences.instance.alignment,
            YesPlayLyricAlignment.center,
          );
        },
      );
    });
  });

  group('第 2 批：YesPlay 桌面壳层与底栏跨宽屏、音量条及亮暗主题', () {
    for (final (label, viewport, brightness) in [
      ('1920x1080 暗色超宽屏', const Size(1920, 1080), Brightness.dark),
      ('1920x1080 亮色超宽屏', const Size(1920, 1080), Brightness.light),
      ('1440x900 暗色宽屏', const Size(1440, 900), Brightness.dark),
      ('1440x900 亮色宽屏', const Size(1440, 900), Brightness.light),
      ('1100x800 中宽屏', const Size(1100, 800), Brightness.light),
      ('780x700 窄宽屏', const Size(780, 700), Brightness.dark),
    ]) {
      testWidgets('$label Rail 72px、Body 衔接与底栏自适应无溢出', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues(<String, Object>{});
        _mockPlatformChannels();

        final audio = ControlledAudioService();
        AudioServiceLoader.setTestOverride(() async => audio);
        final theme = ThemeProvider();
        final carMode = CarModeProvider();
        final favorites = FavoritesProvider(syncOnStart: false);
        PlayerProvider? player;
        Color? railSurface;
        Color? hairline;

        try {
          await tester.runAsync(() async {
            final activePlayer = PlayerProvider();
            player = activePlayer;
            await activePlayer.audioReady.timeout(const Duration(seconds: 10));
            final load = activePlayer.playPlaylist([_song()], 0);
            await audio.waitForPlaylistLoads(1);
            await audio.completeSourceLoad(0);
            await load;
          });

          var selectedIndex = 0;
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<PlayerProvider>.value(value: player!),
                ChangeNotifierProvider<ThemeProvider>.value(value: theme),
                ChangeNotifierProvider<CarModeProvider>.value(value: carMode),
                ChangeNotifierProvider<FavoritesProvider>.value(
                  value: favorites,
                ),
              ],
              child: MaterialApp(
                theme: brightness == Brightness.dark
                    ? ThemeData.dark(useMaterial3: true)
                    : ThemeData.light(useMaterial3: true),
                home: StatefulBuilder(
                  builder: (context, setState) {
                    railSurface = studioYesPlayRailSurface(context);
                    hairline = studioYesPlayChromeHairline(context);
                    return Scaffold(
                      body: Row(
                        children: [
                          StudioYesPlayRail(
                            destinations: const [
                              NavigationRailDestination(
                                icon: Icon(Icons.home_outlined),
                                selectedIcon: Icon(Icons.home_rounded),
                                label: Text('首页'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.album_outlined),
                                selectedIcon: Icon(Icons.album_rounded),
                                label: Text('音乐库'),
                              ),
                            ],
                            selectedIndex: selectedIndex,
                            onDestinationSelected: (i) =>
                                setState(() => selectedIndex = i),
                            onSettingsTap: () {},
                          ),
                          const Expanded(
                            child: StudioYesPlayBody(
                              child: SizedBox.expand(
                                key: ValueKey('yesplay-body-content'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(tester.binding.hasScheduledFrame, isFalse);

          // 1) Rail 72px 与 Body 76px 底部预留契约
          expect(tester.getSize(find.byType(StudioYesPlayRail)).width, 72.0);
          final bodyRect = tester.getRect(
            find.byKey(const ValueKey('yesplay-body-content')),
          );
          expect(bodyRect.width, closeTo(viewport.width - 72.0, 0.01));
          expect(bodyRect.height, closeTo(viewport.height - 76.0, 0.01));

          // 2) 亮暗主题表面与文字对比度清晰
          expect(railSurface, isNotNull);
          expect(hairline, isNotNull);
          if (brightness == Brightness.dark) {
            expect(railSurface!.computeLuminance(), lessThan(0.12));
          } else {
            expect(railSurface!.computeLuminance(), greaterThan(0.85));
          }

          // 3) 底栏总跨度与各关键岛屿热区完整性
          final titleFinder = find.text(_song().displayName);
          final progressFinder = find.byKey(
            const ValueKey('yesplay-bar-progress'),
          );
          final queueFinder = find.byTooltip('播放队列');
          expect(titleFinder, findsOneWidget);
          expect(progressFinder, findsOneWidget);
          expect(queueFinder, findsOneWidget);

          final progressRect = tester.getRect(progressFinder);
          expect(progressRect.height, closeTo(60.0, 0.01));
          expect(progressRect.top, greaterThanOrEqualTo(bodyRect.bottom));

          final trackIsland = find
              .ancestor(of: titleFinder, matching: find.byType(InkWell))
              .first;
          final leftEdge = tester.getRect(trackIsland).left;
          final rightAnchor = viewport.width > 1040
              ? find.byTooltip('静音')
              : queueFinder;
          expect(rightAnchor, findsOneWidget);

          final volumeTrackFinder = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                (w.message?.startsWith('音量 ') ?? false),
          );
          final hasSlider = viewport.width >= 1440;
          expect(
            volumeTrackFinder,
            hasSlider ? findsOneWidget : findsNothing,
          );
          final rightEdge = hasSlider
              ? tester.getRect(volumeTrackFinder).right
              : tester.getRect(rightAnchor).right;
          final barSpan = rightEdge - leftEdge;

          expect(leftEdge, greaterThanOrEqualTo(72.0));
          expect(rightEdge, lessThanOrEqualTo(viewport.width));

          if (viewport.width >= 1920) {
            expect(
              barSpan,
              greaterThan(1500.0),
              reason: '1920 宽屏底栏应打破 1180px 锁死并舒展接近 1640px',
            );
            expect(progressRect.width, greaterThan(600.0));
          } else if (viewport.width >= 1440) {
            expect(
              barSpan,
              greaterThan(1240.0),
              reason: '1440 宽屏底栏应打破 1180px 锁死',
            );
            expect(progressRect.width, greaterThan(440.0));
          }

          // 4) 关键播控按钮均可正常命中不重叠
          for (final tip in const [
            '随机播放',
            '上一首',
            '播放',
            '下一首',
            '循环模式',
            '播放队列',
          ]) {
            final rect = tester.getRect(find.byTooltip(tip));
            expect(rect.left, greaterThanOrEqualTo(72.0), reason: tip);
            expect(rect.right, lessThanOrEqualTo(viewport.width), reason: tip);
            expect(rect.overlaps(progressRect), isFalse, reason: tip);
          }
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          player?.dispose();
          theme.dispose();
          carMode.dispose();
          favorites.dispose();
          await tester.runAsync(() => HistoryRepository().flush());
          await audio.dispose();
          AudioServiceLoader.setTestOverride(null);
        }
      });
    }

    testWidgets('1440x900 宽屏音量条点按、拖拽与静音恢复保持最终音量不回弹', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _mockPlatformChannels();

      final audio = ControlledAudioService();
      AudioServiceLoader.setTestOverride(() async => audio);
      final theme = ThemeProvider();
      final carMode = CarModeProvider();
      PlayerProvider? player;

      try {
        await tester.runAsync(() async {
          final activePlayer = PlayerProvider();
          player = activePlayer;
          await activePlayer.audioReady.timeout(const Duration(seconds: 10));
          await activePlayer.setVolume(0.8, persist: false);
          final load = activePlayer.playPlaylist([_song()], 0);
          await audio.waitForPlaylistLoads(1);
          await audio.completeSourceLoad(0);
          await load;
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<PlayerProvider>.value(value: player!),
              ChangeNotifierProvider<ThemeProvider>.value(value: theme),
              ChangeNotifierProvider<CarModeProvider>.value(value: carMode),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: Row(
                  children: [
                    SizedBox(width: 72),
                    Expanded(
                      child: StudioYesPlayBody(child: SizedBox.expand()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final volumeTrack = find.byWidgetPredicate(
          (w) => w is Tooltip && (w.message?.startsWith('音量 ') ?? false),
        );
        expect(volumeTrack, findsOneWidget);
        final rect = tester.getRect(volumeTrack);

        // 1) 点按音量条到 ~35%
        await tester.tapAt(
          Offset(rect.left + rect.width * 0.35, rect.center.dy),
        );
        await tester.pumpAndSettle();
        expect(player!.volume, closeTo(0.35, 0.08));

        // 2) 快速横向拖拽到 ~80%（验证松手时不会回弹覆盖为拖拽前旧值）
        await tester.dragFrom(
          Offset(rect.left + rect.width * 0.35, rect.center.dy),
          Offset(rect.width * 0.45, 0),
        );
        await tester.pumpAndSettle();
        expect(
          player!.volume,
          closeTo(0.80, 0.10),
          reason: '横向拖拽音量条松手后不应回弹到拖拽前旧值',
        );

        // 3) 静音再取消静音恢复拖拽后的音量
        await tester.tap(find.byTooltip('静音'));
        await tester.pumpAndSettle();
        expect(player!.volume, closeTo(0.0, 0.01));

        await tester.tap(find.byTooltip('取消静音'));
        await tester.pumpAndSettle();
        expect(player!.volume, closeTo(0.80, 0.10));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        player?.dispose();
        theme.dispose();
        carMode.dispose();
        await tester.runAsync(() => HistoryRepository().flush());
        await audio.dispose();
        AudioServiceLoader.setTestOverride(null);
      }
    });
  });

  group('第 2 批：YesPlayPlayerPage 氛围背景、三标签胶囊与评论/队列宽屏空间', () {
    for (final (name, viewport, textScale) in [
      ('1920x1080 宽屏', const Size(1920, 1080), 1.0),
      ('1440x900 宽屏', const Size(1440, 900), 1.0),
      ('900x700 中宽屏', const Size(900, 700), 1.0),
      ('900x420 窄高桌面窗', const Size(900, 420), 1.3),
      ('390x844 竖屏', const Size(390, 844), 1.0),
      ('320x640 极窄竖屏大字号', const Size(320, 640), 1.4),
    ]) {
      testWidgets('$name 氛围层零停帧、三标签切换、评论与队列零溢出', (tester) async {
        await _runYesPlayTest(
          tester,
          viewport: viewport,
          textScale: textScale,
          disableAnimations: false,
          playlist: [_song(), _secondSong()],
          body: (player, kugou) async {
            await tester.pumpAndSettle();

            // 1) 多层氛围背景包含 LinearGradient 与 RadialGradient，静止零停帧
            final decorations = tester
                .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
                .map((c) => c.decoration)
                .whereType<BoxDecoration>()
                .toList();
            expect(
              decorations.any((d) => d.gradient is LinearGradient),
              isTrue,
            );
            expect(
              decorations.any((d) => d.gradient is RadialGradient),
              isTrue,
            );
            expect(tester.binding.transientCallbackCount, 0);

            // 2) 顶部三标签玻璃胶囊紧凑且不与右侧歌词设置按钮重叠
            final dotsFinder = find.byKey(const ValueKey('yesplay-pager-dots'));
            final quickFinder = find.byKey(
              const ValueKey('yesplay-lyric-settings-btn'),
            );
            expect(dotsFinder, findsOneWidget);
            expect(quickFinder, findsOneWidget);
            expect(find.text('歌词'), findsOneWidget);
            expect(find.text('评论'), findsOneWidget);
            expect(find.text('队列'), findsOneWidget);

            final dotsRect = tester.getRect(dotsFinder);
            final quickRect = tester.getRect(quickFinder);
            expect(dotsRect.overlaps(quickRect), isFalse);
            expect(dotsRect.width, lessThan(viewport.width * 0.85));

            // 3) 切换至评论页：零溢出且宽屏充分利用右栏空间
            await tester.tap(find.text('评论'));
            await tester.pumpAndSettle();
            expect(find.byType(CommentsView), findsOneWidget);
            expect(quickFinder, findsNothing);
            final commentsRect = tester.getRect(find.byType(CommentsView));
            expect(commentsRect.left, greaterThanOrEqualTo(0));
            expect(commentsRect.right, lessThanOrEqualTo(viewport.width));
            if (viewport.width >= 1440) {
              expect(commentsRect.width, greaterThan(760.0));
            }

            // 4) 切换至队列页：顶部统计、宽屏专辑列与切歌交互
            await tester.tap(find.text('队列'));
            await tester.pumpAndSettle();
            expect(find.text('播放队列 · 2 首'), findsOneWidget);
            expect(find.text('1 / 2'), findsOneWidget);
            expect(find.text(_secondSong().displayName), findsOneWidget);
            if (viewport.width >= 1440) {
              expect(find.text(_secondSong().album), findsOneWidget);
              final pagerRect = tester.getRect(
                find.byKey(const ValueKey('yesplay-pager')),
              );
              expect(pagerRect.width, greaterThan(760.0));
            } else if (viewport.width < 760) {
              expect(find.text(_secondSong().album), findsNothing);
            }

            // 5) 切回歌词页并验证后台生命周期零回调
            await tester.tap(find.text('歌词'));
            await tester.pumpAndSettle();
            expect(quickFinder, findsOneWidget);
            expect(find.text('第一行高亮主歌词'), findsOneWidget);

            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.inactive,
            );
            await tester.pump();
            expect(tester.binding.transientCallbackCount, 0);
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pumpAndSettle();
          },
        );
      });
    }
  });
}
