import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dpad/dpad.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
// 页面用 material_ui 的 Scaffold/AppBar（其本地化检查认自家类型），测试宿主
// 必须同样用 material_ui 的 MaterialApp（不 import flutter/material）。
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:md3music/core/build_flags.dart';
import 'package:md3music/modules/user/listen_archive_poster_dialog.dart';
import 'package:md3music/modules/user/listen_stats_page.dart';
import 'package:md3music/modules/user/local_listen_stats_view.dart';
import 'package:md3music/modules/user/user_center_page.dart';
import 'package:md3music/providers/favorites_provider.dart';
import 'package:md3music/providers/kugou_provider.dart';
import 'package:md3music/providers/listen_stats_provider.dart';
import 'package:md3music/providers/local_favorites_provider.dart';
import 'package:md3music/providers/local_listen_stats_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/providers/tab_config_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/services/kugou_api/kugou_api_client.dart';

import '../../test_helpers/fake_secure_storage.dart';

/// 统计页数据源 = 云端播放历史（/user/history）聚合派生。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late KugouApiClient client;
  late _StatsApiAdapter adapter;
  late KugouProvider kugou;
  late ListenStatsProvider stats;
  late PlayerProvider player;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    installFakeSecureStorage();
    client = KugouApiClient();
    adapter = _StatsApiAdapter();
    client.dio.httpClientAdapter = adapter;
    final generation = KugouApiClient.markServerStarting();
    KugouApiClient.markServerReady(generation);
    await client.clearCookies();
    kugou = KugouProvider(registerDeviceOnStart: false);
    stats = ListenStatsProvider();
    player = PlayerProvider();
  });

  tearDown(() {
    kugou.dispose();
    stats.dispose();
    player.dispose();
    uninstallFakeSecureStorage();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Widget home = const ListenStatsPage(),
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<KugouProvider>.value(value: kugou),
          ChangeNotifierProvider<ListenStatsProvider>.value(value: stats),
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<LocalListenStatsProvider>(
            create: (_) => _EmptyLocalStats(),
          ),
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<TabConfigProvider>(
            create: (_) => TabConfigProvider(),
          ),
          // SongListItem.build 硬 select 收藏集合，harness 必须提供；
          // syncOnStart=false 防止构造期自动同步云收藏（FakeAsync 下 Dio Timer 挂起）
          ChangeNotifierProvider<FavoritesProvider>(
            create: (_) => FavoritesProvider(syncOnStart: false),
          ),
          ChangeNotifierProvider<LocalFavoritesProvider>(
            create: (_) => LocalFavoritesProvider(),
          ),
        ],
        child: MaterialApp(
          builder: kTvBuild ? Dpad.wrap(theme: const DpadThemeData()) : null,
          home: home,
        ),
      ),
    );
    // initState 拉历史 + 等级；M3ELoadingIndicator 常驻动画，固定拍数推进
    // 注意：总览卡数字计数动画（400ms）与柱状图/进度条交错入场（最长
    // 延迟 600ms + 400ms ≈ 1000ms）都在数据到达、页面重建后才启动，
    // pump 窗口必须覆盖到全部动画收敛，否则断言终值文本（"15 次"）会拿到
    // 动画中间值而失败。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('未登录：显示登录提示（provider 不门控请求，页面门控展示）',
      (tester) async {
    await pumpPage(tester);

    expect(find.text('登录后可查看听歌统计'), findsOneWidget);
    expect(find.text('生成云端档案海报'), findsNothing);
  });

  testWidgets('本地直达无需登录或请求云端数据', (tester) async {
    await pumpPage(
      tester,
      home: const ListenStatsPage(initialSource: ListenStatsSource.local),
    );
    final source = tester.widget<SegmentedButton<ListenStatsSource>>(
      find.byType(SegmentedButton<ListenStatsSource>),
    );
    expect(source.selected, {ListenStatsSource.local});
    expect(find.byType(LocalListenStatsView), findsOneWidget);
    expect(find.text('登录后可查看听歌统计'), findsNothing);
    expect(adapter.historyQueries, isEmpty);
  });

  testWidgets('访客可从用户中心一键进入本地档案', (tester) async {
    await pumpPage(tester, home: const UserCenterPage());
    await tester.tap(find.text('查看本地听歌档案'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalListenStatsView), findsOneWidget);
    expect(adapter.historyQueries, isEmpty);
  });

  group('已登录', () {
    setUp(() async {
      await client.setLoginCookies('token-abc', '10086');
      await kugou.refreshUserInfo();
    });

    testWidgets('窄屏快捷入口分两行，点击档案进入本地，切到云端才加载', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpPage(tester, home: const UserCenterPage());
      expect(
        tester.getTopLeft(find.text('已购')).dy,
        tester.getTopLeft(find.text('听歌档案')).dy,
      );
      for (final width in [320.0, 360.0]) {
        await tester.binding.setSurfaceSize(Size(width, 740));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          tester.getTopLeft(find.text('已购')).dy,
          greaterThan(tester.getTopLeft(find.text('听歌档案')).dy),
        );
      }
      await tester.tap(find.text('听歌档案'));
      await tester.pumpAndSettle();
      expect(find.byType(LocalListenStatsView), findsOneWidget);
      expect(adapter.historyQueries, isEmpty);
      await tester.tap(find.text('云端'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(adapter.historyQueries, hasLength(1));
      expect(find.text('生成云端档案海报'), findsOneWidget);
    });

    testWidgets('云端海报显示账号和排行，窄屏预览可导出完整尺寸 PNG', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpPage(tester);
      expect(find.text('生成云端档案海报'), findsOneWidget);
      if (kTvBuild) {
        final focus = FocusManager.instance.rootScope.descendants.firstWhere(
          (node) => node.canRequestFocus &&
              node.context
                      ?.findAncestorWidgetOfExactType<DpadFocusable>()
                      ?.debugLabel ==
                  'listen-stats/poster',
        );
        focus.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
      } else {
        await tester.tap(find.text('生成云端档案海报'));
      }
      await tester.pumpAndSettle();
      final dialog = find.byType(ListenArchivePosterDialog);
      expect(dialog, findsOneWidget);
      expect(
        tester.widget<ListenArchivePosterDialog>(dialog).fileNamePrefix,
        'TaoTone_CloudArchive',
      );
      for (final text in [
        '桃音 TaoTone', '云端听歌档案', '云端测试用户',
        '累计听歌', '1小时30分', '听歌等级', 'LV.8',
        '本周播放', '15 次', '累计播放', '55 次',
        'TOP 1 · 歌曲', '总歌三', 'TOP 1 · 艺人', '歌手C',
        '近 7 天听歌节律', '桃音 · 云端数据生成', '保存海报到相册',
      ]) {
        expect(
          find.descendant(of: dialog, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
      final poster = find.byWidget(tester
          .element(find.text('桃音 TaoTone'))
          .findAncestorWidgetOfExactType<RepaintBoundary>()!);
      expect(tester.getSize(poster), const Size(360, 540));
      final boundary = tester.renderObject<RenderRepaintBoundary>(poster);
      final png = await tester.runAsync(() => captureListenArchivePng(boundary));
      final data = ByteData.sublistView(png!);
      expect(data.getUint32(0), 0x89504E47);
      expect(data.getUint32(16), 1080);
      expect(data.getUint32(20), 1620);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('七天内无记录时按四个时段展示节律，长标题不溢出', (tester) async {
      final morning = DateTime(2020, 1, 1, 8).millisecondsSinceEpoch ~/ 1000;
      adapter.historyResponse = {
        'status': 1,
        'data': {
          'songs': [
            _StatsApiAdapter._item(
              'old',
              '清晨的第一缕阳光和远处的海浪（现场演奏特别版）',
              '名字很长很长的歌手和他的朋友们',
              '回访专辑',
              12,
              morning,
            ),
          ],
        },
      };
      await pumpPage(tester);
      await tester.tap(find.text('生成云端档案海报'));
      await tester.pumpAndSettle();
      expect(find.text('晨间唤醒师'), findsOneWidget);
      expect(find.text('时段听歌节律'), findsOneWidget);
      expect(find.text('TOP 1 · 专辑'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('只有等级数据时仍可导出，空榜单不显示虚构记录', (tester) async {
      adapter.historyResponse = const {'status': 1, 'data': {'songs': []}};
      await pumpPage(tester);
      await tester.tap(find.text('生成云端档案海报'));
      await tester.pumpAndSettle();
      expect(find.text('LV.8 云端乐迷'), findsOneWidget);
      expect(find.text('暂无记录'), findsNWidgets(2));
      expect(find.text('下一首歌，留给下次相遇。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('没有等级和播放记录时隐藏海报入口', (tester) async {
      adapter.hasGrade = false;
      adapter.historyResponse = const {'status': 1, 'data': {'songs': []}};
      await pumpPage(tester);
      expect(find.text('生成云端档案海报'), findsNothing);
    });

    testWidgets('渲染 4 卡总览 + 时间维度图 + 榜单 + 专辑 banner', (tester) async {
      await pumpPage(tester);

      // 4 卡总览（labels）
      expect(find.text('累计听歌'), findsOneWidget);
      expect(find.text('听歌等级'), findsOneWidget);
      expect(find.text('本周播放'), findsOneWidget);
      expect(find.text('累计播放'), findsOneWidget);
      // 次数合计：本周 10+5=15，累计 15+40=55（pc 累计口径）
      expect(find.text('15 次'), findsOneWidget);
      expect(find.text('55 次'), findsOneWidget);
      // 时间维度（历史条目带 ot → 柱状图与时段出现）
      expect(find.text('最近 7 天'), findsOneWidget);
      expect(find.text('时段偏好'), findsOneWidget);
      expect(find.textContaining('时间维度基于最近 3 条'), findsOneWidget);
      // 榜单
      expect(find.text('常听歌手'), findsOneWidget);
      expect(find.text('歌手C'), findsOneWidget);
      expect(find.text('歌手A'), findsOneWidget);
      expect(find.text('高频歌曲'), findsOneWidget);
      // 40 次同时出现在歌手行（歌手C）与高频歌曲行（总歌三），故 ≥1
      expect(find.text('40次'), findsWidgets);
      // 专辑 banner（专辑二 = 40 > 专辑一 10+5）
      expect(find.text('最常回访专辑'), findsOneWidget);
      expect(find.text('专辑二'), findsOneWidget);
      expect(find.text('40次 · 1首'), findsOneWidget);
    });

    testWidgets('历史无时间戳：时间维度区块降级隐藏', (tester) async {
      adapter.hasGrade = false;
      adapter.historyResponse = {
        'status': 1,
        'data': {
          'songs': [
            {
              'mxid': 1,
              'pc': 1,
              'info': {
                'name': '云歌一',
                'album_name': '回访专辑',
                'singername': '歌手A',
                'hash': 'h-nostamp',
                'timelen': 200000,
              },
            },
          ],
        },
      };
      await pumpPage(tester);

      expect(find.text('最近 7 天'), findsNothing);
      expect(find.text('时段偏好'), findsNothing);
      // 榜单不受影响
      expect(find.text('常听歌手'), findsOneWidget);
      await tester.tap(find.text('生成云端档案海报'));
      await tester.pumpAndSettle();
      final dialog = find.byType(ListenArchivePosterDialog);
      for (final text in ['云端乐迷', '1 首上榜', 'TOP 1 · 专辑', '回访专辑']) {
        expect(
          find.descendant(of: dialog, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  });
}

class _EmptyLocalStats extends LocalListenStatsProvider {
  @override
  Future<void> load({bool force = false}) async {}
}

/// /user/history 的 Dio adapter mock（实机确认结构：songs[] + 嵌套 info{} + pc/ot）。
class _StatsApiAdapter implements HttpClientAdapter {
  final List<Map<String, String>> historyQueries = [];
  bool hasGrade = true;

  static int _secsAgo(int seconds) =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 - seconds;

  static Map<String, dynamic> _item(
    String hash,
    String name,
    String artist,
    String album,
    int pc,
    int ot,
  ) =>
      {
        'mxid': hash.hashCode & 0x7fffffff,
        'ot': ot,
        'pc': pc,
        'op': 1,
        'info': {
          'name': name,
          'singername': artist,
          'album_name': album,
          'hash': hash,
          'timelen': 200000,
        },
      };

  Map<String, dynamic> historyResponse = {
    'status': 1,
    'error_code': 0,
    'data': {
      'songs': [
        _item('w1', '周歌一', '歌手A', '专辑一', 10, _secsAgo(3600)),
        _item('w2', '周歌二', '歌手B', '专辑一', 5, _secsAgo(7200)),
        _item('t3', '总歌三', '歌手C', '专辑二', 40, _secsAgo(9 * 86400)),
      ],
      'has_more': 0,
    },
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path == '/user/detail') {
      return _json(const {
        'status': 1,
        'error_code': 0,
        'data': {'userid': '10086', 'nickname': '云端测试用户'},
      });
    }
    if (path == '/user/grade/info') {
      if (!hasGrade) return ResponseBody.fromString('null', 200);
      return _json(const {
        'status': 1,
        'data': {'p_grade': 8, 'd_sec': 5400, 'duration': 60},
      });
    }
    if (path == '/user/history') {
      historyQueries.add(options.uri.queryParameters);
      return _json(historyResponse);
    }
    return _json(const {});
  }

  ResponseBody _json(Map<String, dynamic> obj) => ResponseBody.fromString(
        jsonEncode(obj),
        200,
        headers: const {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
