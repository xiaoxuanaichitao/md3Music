import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/data/repositories/local_music_repository.dart';
import 'package:md3music/providers/local_favorites_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/services/kugou_api/kugou_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/controlled_audio_service.dart';
import '../test_helpers/fake_secure_storage.dart';

class _FakeAudio extends ControlledAudioService {
  Future<void> addAllAudioSources(dynamic _) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timeout = Duration(seconds: 4);

  Song song(String id, {bool pending = false}) => Song(
    id: id,
    title: id,
    artist: 'A',
    album: 'B',
    duration: const Duration(minutes: 1),
    url: pending ? null : 'https://media.example/$id.mp3',
    isOnline: true,
  );

  test('重叠的 Android SAF 授权只显示一份相同文档', () async {
    SharedPreferences.setMockInitialValues({});
    const parent =
        'content://com.android.externalstorage.documents/tree/primary%3AMusic';
    const child = '$parent%2FAlbum';
    const channel = MethodChannel('com.md3music.md3music/folder_picker');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      final tree = call.arguments['uri'];
      return [
        {
          'filePath': '$tree/document/primary%3AMusic%2FAlbum%2Fsong.mp3',
          'folderPath': '/storage/emulated/0/Music/Album',
          'displayName': 'song.mp3',
          'storageKey': 'primary:Music/Album/song.mp3',
          'title': 'Song',
        },
      ];
    });
    final songs = await LocalMusicRepository().scanSongs(
      customFolders: [parent, child],
      scanOnlySelectedFolders: true,
    );
    expect(songs, hasLength(1));
  });

  test('收藏第 501 首本地歌曲后，重新加载应保留全部收藏', () async {
    SharedPreferences.setMockInitialValues({
      'local_favorite_songs': List<String>.generate(500, (i) => 's$i'),
    });
    final fav = LocalFavoritesProvider();
    final loaded = Completer<void>();
    fav.addListener(() {
      if (!loaded.isCompleted) loaded.complete();
    });
    await loaded.future.timeout(timeout);
    addTearDown(fav.dispose);

    await fav.toggleFavorite('new');
    final before = Set.of(fav.favoriteIds);
    await fav.loadFavorites();

    expect(before, hasLength(501));
    expect(fav.favoriteIds, equals(before));
  });

  group('player stability regressions', () {
    late _FakeAudio audio;
    late PlayerProvider player;
    late _PlaybackUrlAdapter adapter;
    late HttpClientAdapter original;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      installFakeSecureStorage();
      final api = KugouApiClient();
      await api.clearCookies();
      await api.setLoginCookies('fixture-token', 'fixture-user');
      original = api.dio.httpClientAdapter;
      adapter = _PlaybackUrlAdapter(holdPlaybackUrl: true);
      api.dio.httpClientAdapter = adapter;
      KugouApiClient.markServerReady();
      audio = _FakeAudio();
      AudioServiceLoader.setTestOverride(() async => audio);
      player = PlayerProvider(isWindowsForTest: false);
      await player.audioReady.timeout(timeout);
    });

    tearDown(() async {
      player.dispose();
      await audio.dispose();
      AudioServiceLoader.setTestOverride(null);
      KugouApiClient().dio.httpClientAdapter = original;
      uninstallFakeSecureStorage();
    });

    Future<void> complete(int i, Future<void> play) async {
      await audio.waitForPlaylistLoads(i + 1).timeout(timeout);
      await audio.completeSourceLoad(i);
      await play.timeout(timeout);
      audio.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
    }

    test('关闭随机播放后保留追加曲目', () async {
      await complete(0, player.playPlaylist([song('a'), song('b')], 0));
      await player.appendPlaylist([song('c')]);
      final before = player.playlist.map((s) => s.id).toList();
      await player.toggleShuffle();
      await player.toggleShuffle();

      expect(player.playlist.map((s) => s.id).toList(), before);
    });

    test('关闭随机播放后保留手动排序', () async {
      await complete(
        0,
        player.playPlaylist([song('a'), song('b'), song('c')], 0),
      );
      await player.reorderPlaylist(2, 1);
      final before = player.playlist.map((s) => s.id).toList();
      await player.toggleShuffle();
      await player.toggleShuffle();

      expect(player.playlist.map((s) => s.id).toList(), before);
    });

    test('删除当前曲目后点播 C，迟到的 B 链接不能覆盖 C', () async {
      await complete(
        0,
        player.playPlaylist([song('b', pending: true), song('a')], 1),
      );
      final remove = player.removeFromPlaylist(1);
      await adapter.firstPlaybackUrlRequested.future.timeout(timeout);
      await complete(1, player.playPlaylist([song('c')], 0));
      final expectedUrl = player.currentSong!.url;
      adapter.releasePlaybackUrl();
      await Future.any([
        remove,
        audio.waitForPlaylistLoads(3),
      ]).timeout(timeout);
      if (audio.playlistLoads.length > 2) await audio.completeSourceLoad(2);
      await remove.timeout(timeout);

      expect(player.currentSong!.id, 'c');
      expect(player.currentSong!.url, expectedUrl);
    });

    for (final action in ['control', 'next', 'previous']) {
      test('单曲循环应在曲终再次播放（$action）', () async {
        await complete(0, player.playPlaylist([song('a')], 0));
        await player.setLoopMode(AppLoopMode.one);
        if (action == 'next') await player.next();
        if (action == 'previous') await player.previous();
        audio.emitPlaying(true);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        player.debugFeedPositionForTest(const Duration(seconds: 59));
        final count = audio.playCommandCount;
        audio.emitCompleted();
        await Future<void>.delayed(const Duration(milliseconds: 200));

        expect(audio.playCommandCount, count + 1);
      });
    }
  });
}

class _PlaybackUrlAdapter implements HttpClientAdapter {
  _PlaybackUrlAdapter({this.holdPlaybackUrl = false});

  final bool holdPlaybackUrl;
  final Completer<void> firstPlaybackUrlRequested = Completer<void>();
  final Completer<ResponseBody> _heldPlaybackUrl = Completer<ResponseBody>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/song/url' ||
        options.uri.path == '/song/url/new') {
      if (!firstPlaybackUrlRequested.isCompleted) {
        firstPlaybackUrlRequested.complete();
      }
      if (holdPlaybackUrl) return _heldPlaybackUrl.future;
      return ResponseBody.fromString(
        jsonEncode({
          'data': {
            'url': ['https://media.example/recovered.mp3'],
            'quality': '128',
          },
        }),
        200,
        headers: const {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      '{}',
      200,
      headers: const {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  void releasePlaybackUrl() {
    if (_heldPlaybackUrl.isCompleted) return;
    _heldPlaybackUrl.complete(
      ResponseBody.fromString(
        jsonEncode({
          'data': {
            'url': ['https://media.example/recovered.mp3'],
            'quality': '128',
          },
        }),
        200,
        headers: const {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
  }

  @override
  void close({bool force = false}) {}
}
