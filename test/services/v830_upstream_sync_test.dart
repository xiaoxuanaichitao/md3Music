import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/services/playlist_track_add_retry_service.dart';
import 'package:md3music/core/utils/artist_resolver.dart';
import 'package:md3music/core/utils/windows_smooth_wheel.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/modules/player/play_mode_picker_sheet.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/controlled_audio_service.dart';
import '../test_helpers/fake_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WindowsSmoothWheelScope', () {
    testWidgets('启用时接管鼠标滚轮并平滑滚动 2.75x 步长', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: WindowsSmoothWheelScope(
            enabled: true,
            child: ListView.builder(
              controller: controller,
              itemExtent: 60,
              itemCount: 40,
              itemBuilder: (_, i) => Text('Item $i'),
            ),
          ),
        ),
      );

      expect(controller.offset, 0);
      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      tester.binding.handlePointerEvent(pointer.hover(center));
      tester.binding.handlePointerEvent(
        pointer.scroll(const Offset(0, 40)),
      );
      // 首帧起播平滑动画，推进 50ms 后应处于过渡中段而非瞬跳到位
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final midOffset = controller.offset;
      expect(midOffset, greaterThan(0));
      expect(midOffset, lessThan(40 * 2.75));

      await tester.pumpAndSettle();
      // 确认落点为放大后的 2.75 倍（110px）
      expect(controller.offset, closeTo(40 * 2.75, 1.0));
      // 消除未使用变量警告
      expect(center.dx, greaterThan(0));
    });
  });

  group('PlaylistTrackAddRetryService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('首次同步失败后持久化，重启恢复时查重已存在则直接出队不重复写入', () async {
      var addCalls = 0;
      var failedNotified = false;
      final service = PlaylistTrackAddRetryService.forTest(
        addTracks: (_, _) async {
          addCalls++;
          return null;
        },
        checkExisting: (_, _) async => true,
        isLoggedInWhenReady: () async => true,
      );
      addTearDown(service.dispose);

      final ok = await service.syncNewAdd(
        listid: '100',
        globalCollectionId: 'gid-100',
        listName: '我的歌单',
        songData: 'Song|abc|1|2',
        songHash: 'abc',
        onSyncFailed: () => failedNotified = true,
      );

      expect(ok, isFalse);
      expect(failedNotified, isTrue);
      expect(addCalls, 1);

      // 模拟下次启动恢复：checkExisting 返回 true，直接出队且不再次调用 addTracks
      await service.restoreOnStartup();
      expect(addCalls, 1);

      // 队列已清空
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('playlist_track_add_pending_queue_v1'), isNull);
    });

    test('首次失败后重启恢复成功写入并清空待同步队列', () async {
      var shouldSucceed = false;
      var addCalls = 0;
      final service = PlaylistTrackAddRetryService.forTest(
        addTracks: (_, _) async {
          addCalls++;
          return shouldSucceed ? <String, dynamic>{'status': 1} : null;
        },
        checkExisting: (_, _) async => false,
        isLoggedInWhenReady: () async => true,
      );
      addTearDown(service.dispose);

      await service.syncNewAdd(
        listid: '200',
        globalCollectionId: 'gid-200',
        listName: '收藏',
        songData: 'Song|def|1|2',
        songHash: 'def',
      );
      expect(addCalls, 1);

      shouldSucceed = true;
      await service.restoreOnStartup();
      expect(addCalls, 2);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('playlist_track_add_pending_queue_v1'), isNull);
    });
  });

  group('Song & artist_resolver', () {
    test('云盘歌曲不支持库写入，官方在线歌曲支持', () {
      const cloudSong = Song(
        id: 'c1',
        title: 'Cloud',
        artist: 'A',
        album: 'B',
        duration: Duration(seconds: 60),
        isOnline: true,
        isCloud: true,
      );
      const onlineSong = Song(
        id: 'o1',
        title: 'Online',
        artist: 'A',
        album: 'B',
        duration: Duration(seconds: 60),
        isOnline: true,
      );
      expect(cloudSong.supportsLibraryWrite, isFalse);
      expect(onlineSong.supportsLibraryWrite, isTrue);
    });

    test('pickUniqueExactArtistCandidate 仅接受唯一精确同名候选', () {
      final exact = KugouArtistBrief(id: '101', name: 'Chevy');
      final fuzzy = KugouArtistBrief(id: '102', name: 'Chevy Rockets');
      final dup = KugouArtistBrief(id: '103', name: 'chevy');

      expect(
        pickUniqueExactArtistCandidate([fuzzy, exact], '  chevy ')?.id,
        '101',
      );
      expect(
        pickUniqueExactArtistCandidate([fuzzy], 'Chevy'),
        isNull,
      );
      expect(
        pickUniqueExactArtistCandidate([exact, dup], 'Chevy'),
        isNull,
      );
    });
  });

  group('PlayerProvider 心动模式与播放模式直选', () {
    late ControlledAudioService audio;
    late PlayerProvider player;

    Song makeSong(String id) => Song(
      id: id,
      title: id,
      artist: 'Artist',
      album: 'Album',
      duration: const Duration(minutes: 2),
      url: 'https://media.example/$id.mp3',
      isOnline: true,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      installFakeSecureStorage();
      audio = ControlledAudioService();
      AudioServiceLoader.setTestOverride(() async => audio);
      player = PlayerProvider(isWindowsForTest: false);
      await player.audioReady.timeout(const Duration(seconds: 4));
    });

    tearDown(() async {
      player.dispose();
      await audio.dispose();
      AudioServiceLoader.setTestOverride(null);
      uninstallFakeSecureStorage();
    });

    test('切换心动模式后再退出应完整还原原始队列与当前歌曲索引', () async {
      final play = player.playPlaylist(
        [makeSong('s1'), makeSong('s2'), makeSong('s3')],
        1,
      );
      await audio.waitForPlaylistLoads(1).timeout(const Duration(seconds: 4));
      await audio.completeSourceLoad(0);
      await play.timeout(const Duration(seconds: 4));

      expect(player.playlist.map((s) => s.id).toList(), ['s1', 's2', 's3']);
      expect(player.currentSong?.id, 's2');

      await player.selectPlayMode(PlayerPlayMode.heartbeat);
      expect(player.heartbeatEnabled, isTrue);
      expect(player.currentPlayMode, PlayerPlayMode.heartbeat);

      await player.selectPlayMode(PlayerPlayMode.all);
      expect(player.heartbeatEnabled, isFalse);
      expect(player.currentPlayMode, PlayerPlayMode.all);
      expect(player.playlist.map((s) => s.id).toList(), ['s1', 's2', 's3']);
      expect(player.currentIndex, 1);
      expect(player.currentSong?.id, 's2');
    });

    testWidgets('showPlayModePickerSheet 展示 5 种模式并回调选中项', (tester) async {
      PlayerPlayMode? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showPlayModePickerSheet(
                    context: context,
                    currentMode: PlayerPlayMode.all,
                    onSelected: (mode) => picked = mode,
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      expect(find.text('不循环'), findsOneWidget);
      expect(find.text('列表循环'), findsOneWidget);
      expect(find.text('单曲循环'), findsOneWidget);
      expect(find.text('随机播放'), findsOneWidget);
      expect(find.text('心动模式'), findsOneWidget);

      await tester.tap(find.text('心动模式'));
      await tester.pumpAndSettle();

      expect(picked, PlayerPlayMode.heartbeat);
    });
  });
}
