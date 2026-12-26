import 'dart:math' as math;
import 'package:md3music/data/models/album.dart';
import 'package:md3music/modules/album/album_detail_page.dart';
import 'package:md3music/core/layout/adaptive_navigator.dart';
import 'package:md3music/core/layout/desktop_shell.dart';
import 'package:md3music/core/layout/responsive_layout.dart';
import 'package:md3music/core/layout/responsive_shell.dart';
import 'package:md3music/providers/tab_config_provider.dart';
import 'package:md3music/modules/player/full_player_yesplay.dart';
import 'package:md3music/modules/player/full_player_route.dart'
    show playerTabIndex;
import 'package:md3music/modules/player/comments_view.dart';
import 'package:md3music/providers/comment_display_provider.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:md3music/data/models/playlist.dart';
import 'package:md3music/data/repositories/collection_cover_store.dart';
import 'package:md3music/modules/playlist/playlist_page.dart';
import 'package:md3music/widgets/playlist_cover_hero.dart';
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

class _TheatrePlayer extends _Player {
  @override
  Song get currentSong => super.currentSong.copyWith(isOnline: true);
  @override
  List<Song> get playlist => [currentSong, currentSong.copyWith(title: '第二首')];
  @override
  int get currentIndex => 0;
  int? selected;
  @override
  Future<void> playSongAt(int index, {bool autoPlay = true}) async {
    selected = index;
  }

  @override
  Future<void> seek(Duration position, {bool forceNotify = false}) async {
    positionNotifier.value = position;
  }
}

class _TheatreSource extends KugouProvider {
  _TheatreSource() : super(registerDeviceOnStart: false);
  @override
  Future<KugouCommentList?> getComments(
    String hash, {
    String? albumAudioId,
    int page = 1,
  }) async => const KugouCommentList();
  @override
  Future<KugouLyric?> getLyric(
    String hash, {
    String? songName,
    String fmt = 'lrc',
    String? localIdentity,
    bool forceRefresh = false,
    void Function(KugouLyric lyric)? onProgress,
  }) async => const KugouLyric(
    content: '[00:00.00]第一行\n[00:05.00]第二行',
    translatedContent: '[00:00.00]Line one\n[00:05.00]Line two',
  );
}

void main() {
  setUp(() => DesktopLyricService.instance.cancelNativeSyncProbeForTesting());
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('旧播放页偏好迁移并写回 YesPlay', () async {
    SharedPreferences.setMockInitialValues({
      'player_page_style': 'vinylStudio',
      'use_am_style_player': true,
    });
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await theme.amStylePlayerReady;
    expect(theme.playerPageStyle, PlayerPageStyle.yesPlay);
    expect(theme.useAmStylePlayer, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getString('player_page_style'),
      'yesPlay',
    );
  });

  for (final size in const [Size(390, 844), Size(1280, 800), Size(360, 720)]) {
    testWidgets('YesPlay $size 歌词、评论、队列和进度拖拽', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final initial = playerTabIndex.value;
      playerTabIndex.value = 1;
      addTearDown(() => playerTabIndex.value = initial);
      final player = _TheatrePlayer();
      addTearDown(player.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<KugouProvider>(
              create: (_) => _TheatreSource(),
            ),
            ChangeNotifierProvider(create: (_) => CommentDisplayProvider()),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => DeviceProvider()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: size.width == 360),
                child: const YesPlayPlayerPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final deck = find.byKey(const ValueKey('yesplay-deck'));
      final pager = find.byKey(const ValueKey('yesplay-pager'));
      final progress = find.byKey(const ValueKey('yesplay-progress'));
      expect(deck, findsOneWidget);
      expect(pager, findsOneWidget);
      // 顶部升级为紧凑玻璃三标签切换器（歌词 / 评论 / 队列），不展示冗长「正在播放」文案
      expect(find.byKey(const ValueKey('yesplay-pager-dots')), findsOneWidget);
      expect(find.text('正在播放'), findsNothing);
      expect(find.text('歌词'), findsOneWidget);
      expect(find.text('评论'), findsOneWidget);
      expect(find.text('队列'), findsOneWidget);
      // 封面摆正且完全在屏内不被裁切
      final deckRect = tester.getRect(deck);
      expect(deckRect.left, greaterThanOrEqualTo(0));
      expect(deckRect.right, lessThanOrEqualTo(size.width));
      expect(tester.getSize(progress).height, size.width >= 760 ? 60 : 50);
      expect(tester.binding.transientCallbackCount, 0);
      player.play(true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Line two'));
      await tester.pumpAndSettle();
      expect(player.positionNotifier.value, const Duration(seconds: 5));
      if (size.width < 760) {
        expect(deck, findsNothing);
        await tester.tap(find.byKey(const ValueKey('yesplay-mini')));
        await tester.pumpAndSettle();
        expect(deck, findsOneWidget);
      }
      // 左滑切换到评论页
      await tester.fling(pager, const Offset(-320, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.byType(CommentsView), findsOneWidget);
      // 继续左滑切换到队列页
      await tester.fling(pager, const Offset(-320, 0), 1000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('第二首'));
      await tester.pump();
      expect(player.selected, 1);
      // 右滑两次回到正在播放歌词页
      await tester.fling(pager, const Offset(320, 0), 1000);
      await tester.pumpAndSettle();
      await tester.fling(pager, const Offset(320, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Line two'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      player.play(false);
      await tester.pumpAndSettle();
      final rect = tester.getRect(progress);
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();
      expect(player.positionNotifier.value, const Duration(seconds: 50));
      await tester.dragFrom(
        rect.centerLeft + Offset(rect.width * .2, 0),
        Offset(rect.width * .55, 0),
      );
      await tester.pumpAndSettle();
      expect(player.positionNotifier.value.inMilliseconds, closeTo(75000, 20));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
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
  void viewport(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  for (final desktop in [false, true]) {
    testWidgets('Batch C ${desktop ? 'Windows' : '平板'} 满宽详情和双栏样式切换', (
      tester,
    ) async {
      viewport(tester, const Size(1200, 800));
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      const tabs = [
        TabItem(id: 'favorites', label: '收藏'),
        TabItem(id: 'library', label: '曲库'),
      ];
      const rail = [
        NavigationRailDestination(
          icon: Icon(Icons.favorite),
          label: Text('收藏'),
        ),
        NavigationRailDestination(icon: Icon(Icons.album), label: Text('曲库')),
      ];
      Widget page(String id) => Builder(
        builder: (context) => SizedBox.expand(
          key: const Key('master'),
          child: Center(
            child: TextButton(
              onPressed: () => AdaptiveNav.openDetail(
                context,
                (_) => const SizedBox.expand(key: Key('detail')),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ChangeNotifierProvider<PlayerProvider>(
              create: (_) => PlayerProvider(),
            ),
          ],
          child: MaterialApp(
            home: desktop
                ? DesktopShell(
                    visibleTabs: tabs,
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                    pageBuilder: page,
                    railDestinations: rail,
                  )
                : ResponsiveScaffold(
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.favorite),
                        label: '收藏',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.album),
                        label: '曲库',
                      ),
                    ],
                    railDestinations: rail,
                    drawerDestinations: const [],
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                    body: ResponsiveShell(
                      visibleTabs: tabs,
                      selectedIndex: 0,
                      pageBuilder: page,
                    ),
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudioYesPlayRail), findsOneWidget);
      expect(find.byType(DesktopTwoPane), findsNothing);
      expect(find.byType(StudioYesPlayPlayerBar), findsNothing);
      expect(tester.getSize(find.byKey(const Key('master'))).width, 1128);
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('detail'))).width, 1128);
      Navigator.of(tester.element(find.byKey(const Key('detail')))).pop();
      await tester.pumpAndSettle();
      await theme.setStudioDesignStyle(StudioDesignStyle.dynamicGlass);
      await tester.pumpAndSettle();
      expect(find.byType(StudioYesPlayRail), findsNothing);
      expect(find.byType(DesktopTwoPane), findsOneWidget);
      await theme.setStudioDesignStyle(StudioDesignStyle.recordTheater);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopTwoPane), findsNothing);
      expect(find.byType(StudioYesPlayRail), findsOneWidget);
      for (final width in <double>[760, 840, 1024, 1280, 1440, 1600]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.byKey(const Key('master'))).width,
          width - 72,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
  testWidgets('Batch C 侧栏切换与设置入口', (tester) async {
    viewport(tester, const Size(1200, 800));
    var index = 0;
    var settings = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, update) => StudioYesPlayRail(
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: Text('首页'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.album_outlined),
                  selectedIcon: Icon(Icons.album),
                  label: Text('音乐库'),
                ),
              ],
              selectedIndex: index,
              onDestinationSelected: (i) => update(() => index = i),
              onSettingsTap: () => settings = true,
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(StudioYesPlayRail)).width, 72);
    await tester.tap(find.byIcon(Icons.album_outlined));
    await tester.pumpAndSettle();
    expect(index, 1);
    expect(find.byIcon(Icons.album), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    expect(settings, isTrue);
  });
  for (final width in <double>[760, 840, 1024, 1280, 1440, 1600]) {
    testWidgets('Batch C 分段播放条 $width 拖动与暂停停帧', (tester) async {
      viewport(tester, Size(width, 800));
      final player = _TheatrePlayer();
      addTearDown(player.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: width == 1280 ? ThemeData.dark() : ThemeData.light(),
            home: const Scaffold(
              body: Row(
                children: [
                  SizedBox(width: 72),
                  Expanded(child: StudioYesPlayBody(child: SizedBox.expand())),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('夜空'), findsOneWidget);
      expect(find.text('01:40'), findsOneWidget);
      expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);
      expect(
        find.byIcon(Icons.volume_up_rounded),
        width > 1040 ? findsOneWidget : findsNothing,
      );
      final progress = find.byKey(const ValueKey('yesplay-bar-progress'));
      final rect = tester.getRect(progress);
      expect(rect.height, closeTo(60, .01));
      expect(rect.width, inInclusiveRange(189.99, 680.01));
      if (width >= 1440) {
        expect(rect.width, greaterThan(440.0));
      }
      await tester.tapAt(rect.center);
      await tester.pump();
      expect(player.positionNotifier.value.inSeconds, inInclusiveRange(49, 51));
      await tester.dragFrom(
        rect.centerLeft + const Offset(8, 0),
        Offset(rect.width * .7, 0),
      );
      await tester.pumpAndSettle();
      expect(player.positionNotifier.value.inSeconds, inInclusiveRange(67, 79));
      player.play(true);
      await tester.pump();
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      player.play(false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }
  testWidgets('Batch C 宽屏双主卡与快速重温六列方图', (tester) async {
    viewport(tester, const Size(1200, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StudioHeroPair(
                daily: StudioDailyFanHeroCard(
                  songs: songs,
                  onPlay: () {},
                  onOpen: () {},
                ),
                station: StudioStationMeltHeroCard(
                  song: songs.first,
                  playing: false,
                  onPlay: () {},
                ),
              ),
              StudioSpeedDialGrid(songs: songs, onPlay: (_) {}, onMore: () {}),
            ],
          ),
        ),
      ),
    );
    final left = tester.getRect(find.byType(StudioDailyFanHeroCard));
    final right = tester.getRect(find.byType(StudioStationMeltHeroCard));
    expect(left.size, const Size(590, 192));
    expect(right.topLeft, left.topRight + const Offset(20, 0));
    final covers = find.descendant(
      of: find.byType(StudioSpeedDialGrid),
      matching: find.byType(SmartArtworkImage),
    );
    // 6 列正方形：第 6 张（索引 5）仍在第一排，第 7 张（索引 6）换行，且封面为 1:1 正方形
    expect(
      tester.getTopLeft(covers.at(5)).dy,
      tester.getTopLeft(covers.first).dy,
    );
    expect(
      tester.getTopLeft(covers.at(6)).dy,
      greaterThan(tester.getTopLeft(covers.first).dy),
    );
    final coverSize = tester.getSize(covers.first);
    expect(coverSize.width, closeTo(coverSize.height, 0.5));
    expect(tester.takeException(), isNull);
  });
  testWidgets('Batch C 矮窗口独立滚动歌曲表，海报固定且可访问底部操作', (tester) async {
    viewport(tester, const Size(840, 480));
    final controller = ScrollController();
    final search = TextEditingController();
    addTearDown(controller.dispose);
    addTearDown(search.dispose);
    var selected = -1;
    var query = '';
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerProvider>(
        create: (_) => _TheatrePlayer(),
        child: MaterialApp(
          home: StudioTrackTable(
            poster: StudioCoverPoster(
              artwork: null,
              tag: 'album-test',
              kind: '专辑',
              title: '星河',
              subtitle: '桃音',
              description: '很长的简介' * 40,
              onPlay: () {},
              onShuffle: () {},
              onDownload: () {},
              onFavorite: () {},
              onMore: () {},
            ),
            songs: [
              ...songs,
              ...List.generate(40, (i) => songs.last.copyWith(id: 'more-$i')),
            ],
            controller: controller,
            search: search,
            onSearch: (q) => query = q,
            sort: const Icon(Icons.sort),
            onPlay: (i) => selected = i,
          ),
        ),
      ),
    );
    final cover = find.byType(PlaylistCoverHero);
    final origin = tester.getTopLeft(cover);
    expect(find.byIcon(Icons.equalizer_rounded), findsOneWidget);
    await tester.tap(find.text(songs[1].title));
    expect(selected, 1);
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    expect(tester.getTopLeft(cover), origin);
    await tester.drag(cover, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('播放').hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), '桃音');
    expect(query, '桃音');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Batch C 专辑首帧按侧栏后的可用宽度布局', (tester) async {
    viewport(tester, const Size(1200, 800));
    for (final width in <double>[840, 839]) {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => PlayerProvider()),
            ChangeNotifierProvider(create: (_) => CarModeProvider()),
            ChangeNotifierProvider(create: (_) => DeviceProvider()),
          ],
          child: MaterialApp(
            home: Align(
              child: SizedBox(
                width: width,
                child: const AlbumDetailPage(
                  album: Album(
                    id: 'test',
                    name: '星河',
                    artist: '桃音',
                    songCount: 8,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        find.byType(StudioTrackTable),
        width >= 840 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(StudioDetailHeader),
        width < 840 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });
  testWidgets('Batch C 歌单随内容宽度切换海报与 MD3 头部', (tester) async {
    viewport(tester, const Size(1200, 800));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => PlayerProvider()),
          ChangeNotifierProvider(create: (_) => CarModeProvider()),
          ChangeNotifierProvider(create: (_) => DeviceProvider()),
        ],
        child: const MaterialApp(
          home: PlaylistPage(
            playlist: Playlist(
              id: 'test',
              name: '唱片架',
              songCount: 0,
              songs: [],
            ),
          ),
        ),
      ),
    );
    for (final width in <double>[1200, 840, 839, 390]) {
      tester.view.physicalSize = Size(width, width == 390 ? 844 : 800);
      await tester.pump();
      expect(
        find.byType(StudioCoverPoster),
        width >= 840 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(StudioDetailHeader),
        width < 840 ? findsOneWidget : findsNothing,
      );
      if (width >= 840) {
        expect(
          tester.getSize(find.byType(PlaylistCoverHero)),
          const Size.square(260),
        );
        expect(
          tester.getTopLeft(find.text('标题')).dx,
          greaterThan(tester.getTopRight(find.byType(StudioCoverPoster)).dx),
        );
      }
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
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
  test('集合封面保存、重新加载、清除与变更通知', () async {
    final revision = CollectionCoverStore.revision.value;
    await CollectionCoverStore.setOverride(
      'recent',
      const CollectionCoverOverride(
        source: CollectionCoverSource.songId,
        songId: '42',
        fallbackFilePath: 'song.mp3',
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('collection_custom_covers_v1')!;
    await CollectionCoverStore.clearOverride('recent');
    expect(CollectionCoverStore.getCached('recent'), isNull);
    expect((await CollectionCoverStore.loadAll()).isEmpty, isTrue);
    SharedPreferences.setMockInitialValues({
      'collection_custom_covers_v1': saved,
    });
    final restored = (await CollectionCoverStore.loadAll())['recent']!;
    expect(restored.source, CollectionCoverSource.songId);
    expect(restored.songId, '42');
    expect(restored.fallbackFilePath, 'song.mp3');
    expect(CollectionCoverStore.revision.value, revision + 2);
    await CollectionCoverStore.clearOverride('recent');
  });
  testWidgets('集合自动封面、矢量和自选网络图即时切换', (tester) async {
    Widget tile(String? uri) => narrow(
      StudioCollectionCoverTile(
        kind: StudioOrganicCoverKind.liked,
        autoArtworkUri: uri,
      ),
    );
    await tester.pumpWidget(tile(null));
    expect(find.byType(StudioOrganicCover), findsOneWidget);
    await tester.pumpWidget(tile('https://example.invalid/album.jpg'));
    String? art() => tester
        .widget<SmartArtworkImage>(find.byType(SmartArtworkImage))
        .artworkUri;
    expect(art(), 'https://example.invalid/album.jpg');
    await CollectionCoverStore.setOverride(
      'liked',
      const CollectionCoverOverride(source: CollectionCoverSource.vector),
    );
    await tester.pump();
    expect(find.byType(StudioOrganicCover), findsOneWidget);
    await CollectionCoverStore.setOverride(
      'liked',
      const CollectionCoverOverride(
        source: CollectionCoverSource.networkUri,
        artworkUri: 'https://example.invalid/custom.jpg',
      ),
    );
    await tester.pump();
    expect(art(), 'https://example.invalid/custom.jpg');
    await CollectionCoverStore.clearOverride('liked');
    await tester.pumpAndSettle();
    expect(art(), 'https://example.invalid/album.jpg');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
  testWidgets('选图弹窗去重，点击保存并关闭', (tester) async {
    const channel = MethodChannel('PonnamKarthik/fluttertoast');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? toast;
    messenger.setMockMethodCallHandler(channel, (call) async {
      toast = call.arguments['msg'];
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      narrow(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showCollectionCoverPicker(
              context,
              collectionKey: 'recent',
              title: '最近播放',
              candidates: const [
                CollectionCoverCandidate(
                  label: '最近',
                  artworkUri: 'https://example.invalid/a.jpg',
                  songId: '1',
                ),
                CollectionCoverCandidate(
                  label: '重复',
                  artworkUri: 'https://example.invalid/a.jpg',
                ),
              ],
            ),
            child: const Text('更换封面'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('更换封面'));
    await tester.pumpAndSettle();
    expect(find.text('从相册选图'), findsOneWidget);
    expect(find.text('恢复自动封面'), findsOneWidget);
    expect(find.text('使用抽象矢量图'), findsOneWidget);
    expect(find.byType(SmartArtworkImage), findsOneWidget);
    await tester.tap(find.byType(SmartArtworkImage));
    await tester.pumpAndSettle();
    expect(find.byType(SmartArtworkImage), findsNothing);
    expect(CollectionCoverStore.getCached('recent')?.songId, '1');
    expect(toast, '已更新「最近播放」封面');
    await tester.pump(const Duration(seconds: 1)); // Fluttertoast 的一次性计时器。
    expect(tester.binding.hasScheduledFrame, isFalse);
    await CollectionCoverStore.clearOverride('recent');
  });
  testWidgets('窄屏歌单的 MD3 头部与状态栏保持纯净白', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetPadding();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => PlayerProvider()),
          ChangeNotifierProvider(create: (_) => CarModeProvider()),
          ChangeNotifierProvider(create: (_) => DeviceProvider()),
        ],
        child: const MaterialApp(
          home: PlaylistPage(
            playlist: Playlist(
              id: 'test',
              name: '我的唱片',
              songCount: 1366,
              songs: [],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(StudioCoverPoster), findsNothing);
    expect(find.byType(StudioDetailHeader), findsOneWidget);
    expect(
      tester.getSize(find.byType(PlaylistCoverHero)),
      const Size.square(132),
    );
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.text('随机播放'), findsOneWidget);
    final bar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
    expect(bar.backgroundColor, Colors.white);
    expect(bar.flexibleSpace, isNull);
    expect(bar.surfaceTintColor, Colors.transparent);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      Colors.white,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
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
