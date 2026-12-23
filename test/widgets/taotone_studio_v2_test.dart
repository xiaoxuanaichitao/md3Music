import 'package:dpad/dpad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:md3music/core/build_flags.dart';
import 'package:md3music/core/layout/responsive_layout.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/modules/discover/discover_page.dart';
import 'package:md3music/modules/settings/cached_audio_page.dart';
import 'package:md3music/modules/user/listen_stats_page.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:md3music/widgets/smart_artwork_image.dart';
import 'package:md3music/widgets/studio_motion/studio_floating_dock.dart';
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
                  height: hidden ? 44 : 64,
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
        expect(tester.getSize(find.byType(StudioFloatingDock)).height, hidden ? 68 : 88);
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

  testWidgets('滚动缓存开启时切换主题与 Studio，底栏高度不变', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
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
    final before = tester.widget<NavigationBar>(find.byType(NavigationBar));
    await tester.pumpWidget(app(ThemeData.dark()));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(dock)).brightness, Brightness.dark);
    expect(identical(before, tester.widget<NavigationBar>(find.byType(NavigationBar))), isFalse);
    await provider.setTaoToneStudioEnabled(false);
    await tester.pumpAndSettle();
    expect(dock, findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.getSize(body).height, height);
    await provider.setTaoToneStudioEnabled(true);
    await tester.pumpAndSettle();
    expect(dock, findsOneWidget);
    expect(tester.getSize(body).height, height);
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
}
