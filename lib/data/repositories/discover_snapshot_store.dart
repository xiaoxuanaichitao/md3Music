import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../services/kugou_api/kugou_models.dart';

class DiscoverSnapshot {
  const DiscoverSnapshot({
    required this.savedAtMs,
    this.recommendSongs = const [],
    this.personalFmSongs = const [],
    this.homeDiscoverSongs = const [],
    this.newSongs = const [],
    this.topAlbums = const [],
  });

  final int savedAtMs;
  final List<KugouSongDetail> recommendSongs;
  final List<KugouSongDetail> personalFmSongs;
  final List<KugouSongDetail> homeDiscoverSongs;
  final List<KugouSongDetail> newSongs;
  final List<KugouAlbumBrief> topAlbums;

  Map<String, Object> toJson() => {
    'savedAtMs': savedAtMs,
    'recommendSongs': recommendSongs.map(_encodeSong).toList(),
    'personalFmSongs': personalFmSongs.map(_encodeSong).toList(),
    'homeDiscoverSongs': homeDiscoverSongs.map(_encodeSong).toList(),
    'newSongs': newSongs.map(_encodeSong).toList(),
    'topAlbums': topAlbums.map(_encodeAlbum).toList(),
  };

  factory DiscoverSnapshot.fromJson(Map<String, dynamic> data) {
    List<T> read<T>(String key, T Function(Map<String, dynamic>) decode) =>
        (data[key] as List).cast<Map<String, dynamic>>().map(decode).toList();

    return DiscoverSnapshot(
      savedAtMs: data['savedAtMs'] as int,
      recommendSongs: read('recommendSongs', _decodeSong),
      personalFmSongs: read('personalFmSongs', _decodeSong),
      homeDiscoverSongs: read('homeDiscoverSongs', _decodeSong),
      newSongs: read('newSongs', _decodeSong),
      topAlbums: read('topAlbums', _decodeAlbum),
    );
  }
}

Map<String, Object?> _encodeSong(KugouSongDetail item) => {
  'hash': item.hash,
  'songName': item.songName,
  'albumId': item.albumId,
  'albumName': item.albumName,
  'artistId': item.artistId,
  'artistName': item.artistName,
  'duration': item.duration,
  'sqHash': item.sqHash,
  'hqHash': item.hqHash,
  'hash320': item.hash320,
  'hash128': item.hash128,
  'albumAudioId': item.albumAudioId,
  'artworkUri': item.artworkUri,
  'fileName': item.fileName,
  'privilege': item.privilege,
  'albumAudioId2': item.albumAudioId2,
  'songId': item.songId,
  'fileId': item.fileId,
  'playlistSort': item.playlistSort,
  'curMark': item.curMark,
}..removeWhere((_, value) => value == null);

KugouSongDetail _decodeSong(Map<String, dynamic> data) => KugouSongDetail(
  hash: data['hash'] as String,
  songName: data['songName'] as String,
  albumId: data['albumId'] as String?,
  albumName: data['albumName'] as String?,
  artistId: data['artistId'] as String?,
  artistName: data['artistName'] as String?,
  duration: data['duration'] as int,
  sqHash: data['sqHash'] as String?,
  hqHash: data['hqHash'] as String?,
  hash320: data['hash320'] as String?,
  hash128: data['hash128'] as String?,
  albumAudioId: data['albumAudioId'] as String?,
  artworkUri: data['artworkUri'] as String?,
  fileName: data['fileName'] as String?,
  privilege: data['privilege'] as int,
  albumAudioId2: data['albumAudioId2'] as String?,
  songId: data['songId'] as String?,
  fileId: data['fileId'] as int?,
  playlistSort: data['playlistSort'] as int?,
  curMark: data['curMark'] as String?,
);

Map<String, Object?> _encodeAlbum(KugouAlbumBrief item) => {
  'id': item.id,
  'name': item.name,
  'coverUrl': item.coverUrl,
  'artistName': item.artistName,
  'globalCollectionId': item.globalCollectionId,
  'numericId': item.numericId,
  'year': item.year,
}..removeWhere((_, value) => value == null);

KugouAlbumBrief _decodeAlbum(Map<String, dynamic> data) => KugouAlbumBrief(
  id: data['id'] as String,
  name: data['name'] as String,
  coverUrl: data['coverUrl'] as String?,
  artistName: data['artistName'] as String?,
  globalCollectionId: data['globalCollectionId'] as String?,
  numericId: data['numericId'] as String?,
  year: data['year'] as int?,
);

class DiscoverSnapshotStore {
  DiscoverSnapshotStore({Future<Directory> Function()? directoryProvider})
      : _directory = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  Future<void> _pending = Future<void>.value();

  Future<File> _file(String? userId) async {
    final dir = await _directory();
    final id = userId ?? '';
    final safe = id.isEmpty ? 'guest' : RegExp(r'^\d+$').hasMatch(id)
        ? id
        : 'u${utf8.encode(id).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    return File('${dir.path}${Platform.pathSeparator}discover_snapshot_$safe.json');
  }

  Future<DiscoverSnapshot?> load(String? userId) async {
    try {
      await _pending;
      final file = await _file(userId);
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final age = DateTime.now().millisecondsSinceEpoch - (data['savedAtMs'] as int);
      if (age < 0 || age > const Duration(days: 7).inMilliseconds) return null;
      return DiscoverSnapshot.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  // Serialize deletion behind any in-flight write on logout or cache clear.
  Future<void> _enqueue(Future<void> Function() action) =>
      _pending = _pending.then((_) => action()).catchError((_) {});

  Future<void> save(String? userId, DiscoverSnapshot snapshot) => _enqueue(() async {
    final file = await _file(userId);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(snapshot));
    await temp.rename(file.path);
  });

  Future<void> clearForUser(String? userId) => _enqueue(() async {
    final file = await _file(userId);
    for (final target in [file, File('${file.path}.tmp')]) {
      if (await target.exists()) await target.delete();
    }
  });

  Future<void> clearAll() => _enqueue(() async {
    final dir = await _directory();
    final pattern = RegExp(r'^discover_snapshot_(guest|\d+|u[0-9a-f]+)\.json(\.tmp)?$');
    await for (final file in dir.list(followLinks: false)) {
      if (file is File && pattern.hasMatch(file.uri.pathSegments.last)) {
        await file.delete();
      }
    }
  });
}
