import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/data/repositories/discover_snapshot_store.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';

void main() {
  late Directory dir;
  late DiscoverSnapshotStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('taotone_discover_');
    store = DiscoverSnapshotStore(directoryProvider: () async => dir);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  DiscoverSnapshot snapshot({int ageDays = 0}) => DiscoverSnapshot(
    savedAtMs: DateTime.now().subtract(Duration(days: ageDays)).millisecondsSinceEpoch,
    recommendSongs: const [
      KugouSongDetail(
        hash: 'daily',
        songName: '桃音',
        artistName: 'artist',
        artistId: '42',
        albumId: '12',
        albumName: 'album',
        albumAudioId: '34',
        artworkUri: 'https://example.org/art',
        duration: 220,
        fileName: 'song.flac',
        privilege: 5,
        songId: '67',
        sqHash: 'lossless',
      ),
    ],
    personalFmSongs: const [
      KugouSongDetail(hash: 'fm', songName: 'radio', curMark: 'mark'),
    ],
    homeDiscoverSongs: const [KugouSongDetail(hash: 'home', songName: 'home')],
    newSongs: const [KugouSongDetail(hash: 'new', songName: 'new')],
    topAlbums: const [
      KugouAlbumBrief(
        id: 'album',
        name: 'record',
        coverUrl: 'https://example.org/cover',
        artistName: 'artist',
        globalCollectionId: 'global',
        numericId: '123',
        year: 2026,
      ),
    ],
  );

  test('all sections and playback metadata survive a disk round trip', () async {
    final original = snapshot();
    await store.save('123', original);
    final loaded = (await store.load('123'))!;
    expect(loaded.savedAtMs, original.savedAtMs);
    expect(loaded.recommendSongs.single.albumAudioId, '34');
    expect(loaded.recommendSongs.single.sqHash, 'lossless');
    expect(loaded.personalFmSongs.single.curMark, 'mark');
    expect(loaded.homeDiscoverSongs.single.hash, 'home');
    expect(loaded.newSongs.single.hash, 'new');
    expect(loaded.topAlbums.single.globalCollectionId, 'global');
    expect(loaded.toJson(), original.toJson());
  });

  test('account and guest files are isolated, including unsafe IDs', () async {
    await store.save('../A', snapshot());
    expect(await store.load('../a'), isNull);
    expect(await store.load(null), isNull);
    await store.save(null, snapshot());
    await store.clearForUser('../A');
    expect(await store.load('../A'), isNull);
    expect(await store.load(null), isNotNull);
  });

  test('invalid, incomplete and expired snapshots are misses', () async {
    await store.save('42', snapshot(ageDays: 8));
    expect(await store.load('42'), isNull);
    final file = File('${dir.path}/discover_snapshot_42.json');
    await file.writeAsString('{');
    expect(await store.load('42'), isNull);
    await file.writeAsString(jsonEncode({'savedAtMs': snapshot().savedAtMs}));
    expect(await store.load('42'), isNull);
  });

  test('clearAll follows pending writes and preserves unrelated files', () async {
    final other = await File('${dir.path}/player.json').create();
    await Future.wait([
      store.save(null, snapshot()),
      store.save('123', snapshot()),
      store.save('abc', snapshot()),
      store.clearAll(),
    ]);
    expect(dir.listSync().single.path, other.path);
  });
}
