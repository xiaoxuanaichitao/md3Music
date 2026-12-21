import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/core/services/audio_micro_cache_service.dart';
import 'package:md3music/data/models/song.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _mb = 1024 * 1024;
const _url = 'https://music.invalid/track.MP3?token=secret.flac';

Song _song(String id, {bool online = true}) => Song(
  id: id,
  title: id,
  artist: 'artist',
  album: 'album',
  duration: const Duration(minutes: 3),
  isOnline: online,
);

AudioCacheResponse _response({
  int status = 200,
  int length = 4,
  Stream<List<int>>? body,
}) => (
  statusCode: status,
  contentLength: length,
  body: body ?? Stream<List<int>>.fromIterable([
    [1, 2],
    [3, 4],
  ]),
);

// 等到真实 .part 已打开、流已被订阅后再触发切歌，无需固定延时。
class _PausedBody {
  final listening = Completer<void>();
  final cancelled = Completer<void>();
  late final controller = StreamController<List<int>>(
    onListen: () => listening.complete(),
    onCancel: () => cancelled.complete(),
  );

  AudioCacheResponse get response => _response(body: controller.stream);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late AudioMicroCacheService cache;
  late bool wifi;
  late int checks;
  late List<Uri> requests;
  late AudioCacheResponse Function(Uri) respond;

  Future<void> load({bool initialize = true}) async {
    cache = AudioMicroCacheService.forTesting(
      cacheDirProvider: () async => dir,
      isWifiOrEthernetChecker: () async {
        checks++;
        return wifi;
      },
      downloader: (uri) async {
        requests.add(uri);
        return respond(uri);
      },
    );
    if (initialize) {
      await cache.init();
      await cache.reconciliation;
    }
  }

  Future<void> reload() async {
    cache.dispose();
    await load();
  }

  Future<void> play(String id, [String quality = '320', String url = _url]) =>
      cache.onPlaybackSourceStarted(_song(id), quality, url);
  Future<void> next(String id) =>
      cache.prefetchNextSong(_song(id), '320', 'https://music.invalid/$id.mp3');
  Future<String?> hit(String id, [String quality = '320']) =>
      cache.resolveLocalAudioPath(id, quality);
  List<String> names() =>
      dir.listSync().map((file) => file.uri.pathSegments.last).toList();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('taotone_audio_');
    wifi = false;
    checks = 0;
    requests = [];
    respond = (_) => _response();
    await load();
  });

  tearDown(() async {
    await cache.clearCache();
    cache.dispose();
    await dir.delete(recursive: true);
  });

  test('metadata survives reload and offline playback uses the exact file', () async {
    final song = _song('hash').copyWith(
      title: '海边',
      artist: '林间',
      album: '夏日',
      artworkUri: 'https://music.invalid/cover.jpg',
      albumId: 'album-id',
      albumAudioId: 'audio-id',
      duration: const Duration(milliseconds: 123456),
    );
    await cache.onPlaybackSourceStarted(song, 'flac', _url);
    await play('other');
    await reload();
    final entries = cache.cachedEntries;
    expect(entries.map((e) => e.hash), ['other', 'hash']);
    expect(entries.clear, throwsUnsupportedError);
    final entry = entries.last;
    expect(entry.title, song.title);
    expect(entry.artist, song.artist);
    expect(entry.artworkUri, song.artworkUri);
    expect(entry.durationMs, 123456);
    expect(entry.qualityLabel, '无损 FLAC');
    expect(entry.sizeBytes, 4);
    expect(File(entry.filePath).existsSync(), isTrue);
    expect(await hit('hash', 'flac'), entry.filePath);
    expect(cache.cachedEntries.first.hash, 'hash');
    expect(entry.playCount, 1);
    await cache.setEnabled(false);
    final local = entry.toOfflineSong();
    expect(local.id, song.id);
    expect(local.title, song.title);
    expect(local.artist, song.artist);
    expect(local.album, song.album);
    expect(local.albumId, song.albumId);
    expect(local.albumAudioId, song.albumAudioId);
    expect(local.artworkUri, song.artworkUri);
    expect(local.duration, song.duration);
    expect(local.isOnline, isFalse);
    expect(local.localPath, entry.filePath);
    expect(local.url, isNull);
    expect(requests, hasLength(2));
  });

  test('legacy metadata is backfilled without downloading again', () async {
    for (final id in ['play', 'next', 'smart']) {
      await play(id);
    }
    final index = File('${dir.path}/index.json');
    final data = jsonDecode(await index.readAsString()) as Map;
    for (final entry in data.values.cast<Map>()) {
      for (final field in [
        'title', 'artist', 'album', 'artworkUri', 'albumId', 'albumAudioId',
        'durationMs',
      ]) {
        entry.remove(field);
      }
    }
    await index.writeAsString(jsonEncode(data));
    await reload();
    final legacy = cache.cachedEntries.first;
    expect(legacy.title, isEmpty);
    expect(legacy.toOfflineSong().title, legacy.hash);
    expect(legacy.artist, isEmpty);
    expect(legacy.artworkUri, isNull);
    expect(legacy.durationMs, 0);
    await play('play');
    await next('next');
    await cache.runSmartFavoriteCache(
      candidates: [_song('smart')],
      quality: '320',
      resolveUrl: (_, _) async => fail('unexpected URL resolution'),
    );
    await reload();
    expect(cache.cachedEntries.map((e) => e.title), ['smart', 'next', 'play']);
    expect(requests, hasLength(3));
  });

  test('offline loads count only the actual file, including file URIs', () async {
    await play('same');
    await play('same', 'flac');
    final track = cache.cachedEntries.last;
    final song = track.toOfflineSong();
    cache.onFileSourceLoaded(song, '${track.filePath}.other');
    expect(cache.cachedEntries.first.quality, 'flac');
    cache.onFileSourceLoaded(song, Uri.file(track.filePath).toString());
    expect(cache.cachedEntries.first.quality, '320');
    expect(cache.cachedEntries.first.playCount, track.playCount + 1);
    expect(cache.cachedEntries.last.playCount, 2);
    cache.onFileSourceLoaded(_song('same'), track.filePath);
    expect(cache.cachedEntries.first.playCount, track.playCount + 1);
  });

  test('deletion removes only the selected quality and persists', () async {
    await play('a');
    await play('a', 'flac');
    final removed = cache.cachedEntries.first;
    var changes = 0;
    cache.addListener(() => changes++);
    expect(await cache.deleteEntry('a', 'flac'), isTrue);
    expect(changes, 1);
    expect(File(removed.filePath).existsSync(), isFalse);
    expect(await cache.deleteEntry('a', 'flac'), isFalse);
    expect(cache.cachedBytes, 4);
    await reload();
    expect(cache.cachedEntries.single.quality, '320');
    expect(await hit('a'), isNotNull);
    expect(await hit('a', 'flac'), isNull);
  });

  test('deleting an unfinished entry cancels publication', () async {
    final body = _PausedBody();
    respond = (_) => body.response;
    final pending = play('pending');
    await body.listening.future;
    expect(await cache.deleteEntry('pending', '320'), isFalse);
    await body.cancelled.future;
    await pending;
    expect(cache.cachedEntries, isEmpty);
    expect(names().where((name) => name.contains('.part.')), isEmpty);
  });

  test('defaults allow mobile caching and all preferences survive reload', () async {
    expect(cache.enabled, isTrue);
    expect(cache.prefetchNextEnabled, isTrue);
    expect(cache.wifiOnly, isFalse);
    expect(cache.maxCacheBytes, 512 * _mb);
    expect(kAudioMicroCacheLimitOptions, [
      256 * _mb, 512 * _mb, 1024 * _mb, 2048 * _mb,
      3072 * _mb, 5120 * _mb,
    ]);
    await cache.setEnabled(false);
    await cache.setPrefetchNextEnabled(false);
    await cache.setWifiOnly(true);
    expect(cache.smartFavoriteCacheEnabled, isTrue);
    await cache.setSmartFavoriteCacheEnabled(false);
    await cache.setMaxCacheBytes(5120 * _mb);
    await reload();
    expect(cache.enabled, isFalse);
    expect(cache.prefetchNextEnabled, isFalse);
    expect(cache.wifiOnly, isTrue);
    expect(cache.smartFavoriteCacheEnabled, isFalse);
    expect(cache.maxCacheBytes, 5120 * _mb);
    await play('disabled');
    expect(requests, isEmpty);
  });

  test('lookup awaits initialization and reads legacy indexes', () async {
    await next('legacy');
    final index = File('${dir.path}/index.json');
    final data = jsonDecode(await index.readAsString()) as Map;
    (data.values.single as Map)
      ..remove('playCount')
      ..remove('favorite');
    await index.writeAsString(jsonEncode(data));
    cache.dispose();
    await load(initialize: false);
    expect(await hit('legacy'), isNotNull);
    await cache.setMaxCacheBytes(1024);
    final updated = jsonDecode(await index.readAsString()) as Map;
    expect(updated.values.single['playCount'], 2);
    expect(updated.values.single['favorite'], isFalse);
  });

  test('favorites and repeat plays outrank newer casual tracks', () async {
    await next('loved');
    await next('frequent');
    await hit('frequent');
    await hit('frequent');
    cache.syncFavoriteSongIds({'loved'});
    await next('casual');
    await next('casual2');
    await reload();
    await cache.setMaxCacheBytes(8);
    expect(await hit('casual'), isNull);
    expect(await hit('casual2'), isNull);
    expect(await hit('frequent'), isNotNull);
    expect(await hit('loved'), isNotNull);
  });

  test('recaching at a new quality carries forward plays and favorites', () async {
    cache.syncFavoriteSongIds({'a'});
    await next('a');
    await hit('a');
    await play('a', 'flac');
    final index = File('${dir.path}/index.json');
    final data = jsonDecode(await index.readAsString()) as Map;
    expect(data['a|flac']['playCount'], 3);
    expect(data['a|flac']['favorite'], isTrue);
  });

  Future<int> smart(List<String> ids, List<String> resolved) =>
      cache.runSmartFavoriteCache(
        candidates: [_song('local', online: false), _song(''), ...ids.map((id) => _song(id))],
        quality: '320',
        spacing: Duration.zero,
        resolveUrl: (song, quality) async {
          resolved.add(song.id);
          return _url;
        },
      );

  test('smart caching skips hits and stops at headroom without eviction', () async {
    final resolved = <String>[];
    await cache.setMaxCacheBytes(14);
    await next('existing');
    cache.syncFavoriteSongIds({'a', 'b', 'c'});
    expect(await smart(['existing', 'a', 'a', 'b', 'c'], resolved), 2);
    expect(resolved, ['a', 'b']);
    expect(await hit('existing'), isNotNull);
    expect(await hit('a'), isNotNull);
    expect(await smart(['c'], resolved), 0);
    expect(resolved, ['a', 'b']);
    await cache.setMaxCacheBytes(15);
    expect(await smart(['too-large'], resolved), 0);
    expect(cache.cachedBytes, 12);
    expect(await hit('existing'), isNotNull);
  });

  test('smart caching obeys both switches and WiFi', () async {
    final resolved = <String>[];
    await cache.setEnabled(false);
    expect(await smart(['a'], resolved), 0);
    await cache.setEnabled(true);
    await cache.setSmartFavoriteCacheEnabled(false);
    expect(await smart(['a'], resolved), 0);
    await cache.setSmartFavoriteCacheEnabled(true);
    await cache.setWifiOnly(true);
    expect(await smart(['a'], resolved), 0);
    expect(resolved, isEmpty);
    wifi = true;
    expect(await smart(['a'], resolved), 1);
    expect(resolved, ['a']);
  });

  test('clearing during URL resolution invalidates the smart run', () async {
    final started = Completer<void>();
    final url = Completer<String?>();
    final run = cache.runSmartFavoriteCache(
      candidates: [_song('a')],
      quality: '320',
      resolveUrl: (_, _) {
        started.complete();
        return url.future;
      },
    );
    await started.future;
    await cache.clearCache();
    url.complete(_url);
    expect(await run, 0);
    expect(requests, isEmpty);
    expect(names(), isEmpty);
  });

  test('smart runs yield to foreground playback and never overlap', () async {
    final paused = _PausedBody();
    respond = (_) => paused.response;
    final resolved = <String>[];
    final first = smart(['a'], resolved);
    await paused.listening.future;
    expect(await smart(['b'], resolved), 0);
    final playing = _PausedBody();
    respond = (_) => playing.response;
    final foreground = play('current');
    await playing.listening.future;
    expect(await first, 0);
    expect(paused.cancelled.isCompleted, isTrue);
    expect(await smart(['c'], resolved), 0);
    expect(resolved, ['a']);
    cache.onPlaybackSourceStopped('current');
    await foreground;
  });

  test('atomic publication, exact hash and quality, safe extension and index', () async {
    final paused = _PausedBody();
    respond = (_) => paused.response;
    final writing = play('a');
    await paused.listening.future;
    expect(names().single, contains('.mp3.part.'));
    expect(await hit('a'), isNull);
    expect(cache.cachedBytes, 0);
    paused.controller.add([1, 2, 3, 4]);
    await paused.controller.close();
    await writing;
    final path = (await hit('a'))!;
    expect(path, endsWith('.mp3'));
    expect(await File(path).readAsBytes(), [1, 2, 3, 4]);
    expect(await hit('a', 'flac'), isNull);
    expect(await hit('A'), isNull);
    expect(names().where((name) => name.contains('.part.')), isEmpty);
    final raw = File('${dir.path}/index.json').readAsStringSync();
    expect(raw, isNot(contains('secret')));
    final item = jsonDecode(raw)['a|320'];
    expect(item['hash'], 'a');
    expect(item['quality'], '320');
    expect(item['sizeBytes'], 4);
    expect(item['lastAccessedMs'], greaterThan(0));
    expect(item['fileName'], File(path).uri.pathSegments.last);
    await play('a');
    expect(requests, hasLength(1));
    respond = (_) => _response();
    await play('a', 'flac', 'http://music.invalid/unknown.bin?ext=.ogg');
    expect(await hit('a', 'flac'), endsWith('.audio'));
    expect(await hit('a'), path);
    await reload();
    expect(cache.cachedBytes, 8);
    expect(cache.cachedSongCount, 2);
    expect(await hit('a'), path);
    await cache.setEnabled(false);
    expect(await hit('a'), isNull);
  });

  test('local sources and non-HTTP URLs never trigger a download', () async {
    await cache.onPlaybackSourceStarted(_song('local', online: false), '320', _url);
    await play('a', '320', 'file:///data/a.mp3');
    await play('b', '320', 'content://music/b');
    await play('c', '320', 'http:relative');
    expect(requests, isEmpty);
    expect(names(), isEmpty);
  });

  test('separators in either key component cannot alias or escape the cache', () async {
    await play('../A|b', 'c');
    await play('../A', 'b|c');
    final first = (await hit('../A|b', 'c'))!;
    final second = (await hit('../A', 'b|c'))!;
    expect(first, isNot(second));
    expect(File(first).parent.absolute.path, dir.absolute.path);
    expect(File(second).parent.absolute.path, dir.absolute.path);
    await reload();
    expect(await hit('../A|b', 'c'), first);
    expect(await hit('../A', 'b|c'), second);
  });

  test('rejects truncated, empty, failed and non-200 streams', () async {
    for (final bad in [
      _response(length: 5),
      _response(status: 206),
      _response(status: 404),
      _response(length: -1, body: const Stream<List<int>>.empty()),
      _response(body: Stream<List<int>>.error(StateError('broken'))),
    ]) {
      respond = (_) => bad;
      await play('bad');
      expect(names(), isEmpty);
      expect(cache.cachedSongCount, 0);
      expect(await hit('bad'), isNull);
    }
  });

  test('checks both declared and streamed sizes, accepts exact cap', () async {
    respond = (_) => _response(length: 160 * _mb + 1);
    await play('huge');
    await cache.setMaxCacheBytes(8);
    respond = (_) => _response(length: 5);
    await play('declared');
    respond = (_) => _response(
      length: -1,
      body: Stream<List<int>>.fromIterable([[1, 2], [3, 4, 5]]),
    );
    await play('oversized');
    expect(names(), ['index.json']);
    respond = (_) => _response(length: -1);
    await play('ok');
    expect(cache.cachedBytes, 4);
  });

  test('stop aborts an open stream, removes part and permits immediate retry', () async {
    final paused = _PausedBody();
    respond = (_) => paused.response;
    final first = play('a');
    await paused.listening.future;
    expect(names().single, contains('.part.'));
    cache.onPlaybackSourceStopped('a');
    respond = (_) => _response();
    final retry = play('a');
    await paused.cancelled.future;
    await Future.wait([first, retry]);
    expect(names().where((name) => name.contains('.part.')), isEmpty);
    expect(await hit('a'), isNotNull);
    expect(cache.cachedBytes, 4);
    expect(requests, hasLength(2));
  });

  test('prefetch and playback obey WiFi policy while offline hits still work', () async {
    await next('mobile');
    expect(checks, 0);
    expect(await hit('mobile'), isNotNull);
    await cache.setPrefetchNextEnabled(false);
    await next('off');
    await cache.setPrefetchNextEnabled(true);
    await cache.setWifiOnly(true);
    await next('blocked');
    await play('also-blocked');
    expect(checks, 2);
    expect(requests, hasLength(1));
    expect(await hit('mobile'), isNotNull);
    wifi = true;
    await next('wifi');
    expect(await hit('wifi'), isNotNull);
    expect(requests, hasLength(2));
  });

  test('deduplicates and promotes prefetch without cancelling playback', () async {
    final current = _PausedBody();
    final stale = _PausedBody();
    respond = (uri) => switch (uri.path) {
      '/a.mp3' => current.response,
      '/b.mp3' => stale.response,
      _ => _response(),
    };
    final a = next('a');
    await current.listening.future;
    final joined = play('a');
    final b = next('b');
    await stale.listening.future;
    await next('c');
    await b;
    expect(stale.cancelled.isCompleted, isTrue);
    expect(current.cancelled.isCompleted, isFalse);
    expect(await hit('b'), isNull);
    expect(await hit('c'), isNotNull);
    current.controller.add([1, 2, 3, 4]);
    await current.controller.close();
    await Future.wait([a, joined]);
    expect(await hit('a'), isNotNull);
    expect(requests, hasLength(3));
    expect(cache.cachedBytes, 8);
  });

  test('LRU on write and limit reduction preserves recent hits', () async {
    await cache.setMaxCacheBytes(12);
    await next('a');
    await next('b');
    await next('c');
    expect(await hit('a'), isNotNull);
    await next('d');
    expect(cache.cachedBytes, 12);
    expect(await hit('b'), isNull);
    await cache.setMaxCacheBytes(8);
    expect(await hit('c'), isNull);
    expect(await hit('a'), isNotNull);
    expect(await hit('d'), isNotNull);
    expect(cache.cachedBytes, 8);
    expect(cache.cachedSongCount, 2);
  });

  test('disabling prefetch leaves playback active until master switch is off', () async {
    final playing = _PausedBody();
    final upcoming = _PausedBody();
    respond = (uri) => uri.path == '/b.mp3' ? upcoming.response : playing.response;
    final a = play('a');
    final b = next('b');
    await Future.wait([playing.listening.future, upcoming.listening.future]);
    await cache.setPrefetchNextEnabled(false);
    await b;
    expect(upcoming.cancelled.isCompleted, isTrue);
    expect(playing.cancelled.isCompleted, isFalse);
    await cache.setEnabled(false);
    await a;
    expect(playing.cancelled.isCompleted, isTrue);
    expect(names(), isEmpty);
  });

  test('eviction avoids the playing hash until stopped', () async {
    await cache.setMaxCacheBytes(8);
    await play('current');
    await next('b');
    await next('c');
    expect(await hit('b'), isNull);
    cache.onPlaybackSourceStopped('current');
    await next('d');
    expect(await hit('current'), isNull);
    expect(await hit('c'), isNotNull);
  });

  test('startup reconciles deleted and damaged files and removes orphans', () async {
    await next('a');
    await next('b');
    await next('c');
    await File((await hit('a'))!).delete();
    await File((await hit('b'))!).writeAsBytes([0]);
    await File('${dir.path}/orphan.part.1').writeAsBytes([0]);
    await reload();
    expect(cache.cachedSongCount, 1);
    expect(cache.cachedBytes, 4);
    expect(await hit('c'), isNotNull);
    expect(names(), hasLength(2));
    await File('${dir.path}/index.json').writeAsString('{');
    await reload();
    expect(cache.cachedSongCount, 0);
    expect(names(), ['index.json']);
  });

  test('clear cancels in-flight writes and pending saves and notifies', () async {
    await play('done');
    expect(await hit('done'), isNotNull);
    final paused = _PausedBody();
    respond = (_) => paused.response;
    final writing = next('pending');
    await paused.listening.future;
    var notifications = 0;
    cache.addListener(() => notifications++);
    await cache.clearCache();
    await writing;
    expect(paused.cancelled.isCompleted, isTrue);
    expect(notifications, 1);
    expect(cache.cachedBytes, 0);
    expect(cache.cachedSongCount, 0);
    expect(names(), isEmpty);
    await reload();
    expect(names(), isEmpty);
  });
}
