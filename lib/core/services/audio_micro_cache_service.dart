import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/song.dart';
import '../../providers/player_provider.dart';
import '../utils/local_media_path.dart';

const _mb = 1024 * 1024;
const kAudioMicroCacheLimitOptions = <int>[
  256 * _mb,
  512 * _mb,
  1024 * _mb,
  2048 * _mb,
  3 * 1024 * _mb,
  5 * 1024 * _mb,
];

typedef AudioCacheResponse = ({
  int statusCode,
  int contentLength,
  Stream<List<int>> body,
});

const _extensions = {'.flac', '.mp3', '.m4a', '.aac', '.ogg', '.wav', '.audio'};

bool _hasWifiOrEthernet(List<ConnectivityResult> results) =>
    results.contains(ConnectivityResult.wifi) ||
    results.contains(ConnectivityResult.ethernet);

// 转义分隔符而不丢弃字符。磁盘文件名再做摘要，避免 Windows 大小写、
// 保留名和路径长度限制导致两个不同的键指向同一文件。
String _key(String hash, String quality) =>
    '${Uri.encodeComponent(hash)}|${Uri.encodeComponent(quality)}';

String _stem(String key) => sha256.convert(utf8.encode(key)).toString();

String formatAudioCacheBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB'];
  var size = bytes.toDouble();
  var i = 0;
  while (size >= 1024 && i < units.length - 1) {
    size /= 1024;
    i++;
  }
  return '${size.toStringAsFixed(size % 1 == 0 ? 0 : 1)} ${units[i]}';
}

@immutable
class CachedAudioEntry {
  const CachedAudioEntry({
    required this.hash,
    required this.quality,
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.lastAccessedMs,
    required this.playCount,
    required this.favorite,
    required this.title,
    required this.artist,
    required this.album,
    required this.artworkUri,
    required this.albumId,
    required this.albumAudioId,
    required this.durationMs,
  });

  final String hash;
  final String quality;
  final String fileName;
  final String filePath;
  final int sizeBytes;
  final int lastAccessedMs;
  final int playCount;
  final bool favorite;
  final String title;
  final String artist;
  final String album;
  final String? artworkUri;
  final String? albumId;
  final String? albumAudioId;
  final int durationMs;

  String get displayTitle => title.isNotEmpty ? title : hash;

  String get qualityLabel => switch (quality.toLowerCase()) {
    'hires' || 'high_res' => 'Hi-Res',
    'flac' => '无损 FLAC',
    '320' => '高品 320k',
    'high' => '高品',
    '128' => '标准',
    'viper_tape' => '蝰蛇母带',
    _ => quality.toUpperCase(),
  };

  Song toOfflineSong() => Song(
    id: hash,
    localPath: filePath,
    isOnline: false,
    title: displayTitle,
    artist: artist,
    album: album,
    artworkUri: artworkUri,
    albumId: albumId,
    albumAudioId: albumAudioId,
    quality: quality,
    duration: Duration(milliseconds: durationMs),
  );
}

class _Entry {
  _Entry(
    this.hash,
    this.quality,
    this.fileName,
    this.sizeBytes,
    this.lastAccessedMs, {
    this.playCount = 1,
    this.favorite = false,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.artworkUri,
    this.albumId,
    this.albumAudioId,
    this.durationMs = 0,
  });

  final String hash;
  final String quality;
  final String fileName;
  final int sizeBytes;
  int lastAccessedMs;
  int playCount;
  bool favorite;
  String title;
  String artist;
  String album;
  String? artworkUri;
  String? albumId;
  String? albumAudioId;
  int durationMs;

  void updateMetadata(Song song) {
    title = song.title;
    artist = song.artist;
    album = song.album;
    artworkUri = song.artworkUri;
    albumId = song.albumId;
    albumAudioId = song.albumAudioId;
    durationMs = song.duration.inMilliseconds;
  }

  CachedAudioEntry snapshot(String filePath) => CachedAudioEntry(
    hash: hash,
    quality: quality,
    fileName: fileName,
    filePath: filePath,
    sizeBytes: sizeBytes,
    lastAccessedMs: lastAccessedMs,
    playCount: playCount,
    favorite: favorite,
    title: title,
    artist: artist,
    album: album,
    artworkUri: artworkUri,
    albumId: albumId,
    albumAudioId: albumAudioId,
    durationMs: durationMs,
  );

  int get affinityScore => (favorite ? 100 : 0) + math.min(playCount, 50) * 5;

  Map<String, Object?> toJson() => {
    'title': title,
    'artist': artist,
    'album': album,
    'artworkUri': artworkUri,
    'albumId': albumId,
    'albumAudioId': albumAudioId,
    'durationMs': durationMs,
    'playCount': playCount,
    'favorite': favorite,
    'hash': hash,
    'quality': quality,
    'fileName': fileName,
    'sizeBytes': sizeBytes,
    'lastAccessedMs': lastAccessedMs,
  };
}

class _Download {
  _Download(this.song, this.prefetch, this.smart);

  bool smart;
  String? partPath;

  Song song;
  String get hash => song.id;
  bool prefetch;
  bool cancelled = false;
  bool finishing = false;
  late final Future<void> done;
  HttpClient? client;
  StreamIterator<List<int>>? iterator;

  Future<AudioCacheResponse> open(Uri uri) async {
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    client = http;
    final request = await http.getUrl(uri);
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    return (
      statusCode: response.statusCode,
      contentLength: response.contentLength,
      body: response,
    );
  }

  void cancel() {
    if (cancelled) return;
    cancelled = true;
    client?.close(force: true);
    unawaited(iterator?.cancel().catchError((_) {}));
  }
}

/// 独立于播放器的可丢弃副本。只发布校验完成的文件，绝不持久化签名 URL。
class AudioMicroCacheService extends ChangeNotifier {
  AudioMicroCacheService._(
    this._cacheDirProvider,
    this._checkWifi,
    this._download,
  );

  @visibleForTesting
  AudioMicroCacheService.forTesting({
    required Future<Directory> Function() cacheDirProvider,
    required Future<bool> Function() isWifiOrEthernetChecker,
    required Future<AudioCacheResponse> Function(Uri) downloader,
  }) : this._(cacheDirProvider, isWifiOrEthernetChecker, downloader);

  static final instance = AudioMicroCacheService._(
    () async {
      final support = await getApplicationSupportDirectory();
      return Directory('${support.path}${Platform.pathSeparator}audio_micro_cache');
    },
    () async => _hasWifiOrEthernet(await Connectivity().checkConnectivity()),
    null,
  );

  static const _enabledKey = 'settings_audio_micro_cache_enabled';
  static const _prefetchKey = 'settings_audio_micro_cache_prefetch_next';
  static const _smartKey = 'settings_audio_micro_cache_smart_favorites';
  static const _wifiKey = 'settings_audio_micro_cache_wifi_only';
  static const _limitKey = 'settings_audio_micro_cache_max_bytes';

  final Future<Directory> Function() _cacheDirProvider;
  final Future<bool> Function() _checkWifi;
  final Future<AudioCacheResponse> Function(Uri)? _download;
  final _entries = <String, _Entry>{};
  final _jobs = <String, _Download>{};
  final _pending = <_Download>{};
  late final Directory _dir;
  late final SharedPreferences _prefs;
  Future<void>? _initialization;
  Future<void>? _clearing;
  Timer? _saveTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  String? _playingHash;
  int _serial = 0;
  int _lastTime = 0;
  bool _ready = false;
  bool _disposed = false;
  bool _smartFavorites = true;
  bool _smartRunning = false;
  int _generation = 0;
  int _sourceRevision = 0;
  Set<String>? _favoriteIds;
  late final Future<void> _reconciliation;

  @visibleForTesting
  Future<void> get reconciliation => _reconciliation;

  bool get smartFavoriteCacheEnabled => _smartFavorites;
  bool _enabled = true;
  bool _prefetch = true;
  bool _wifiOnly = false;
  int _limit = 512 * _mb;
  int _bytes = 0;

  bool get enabled => _enabled;
  bool get prefetchNextEnabled => _prefetch;
  bool get wifiOnly => _wifiOnly;
  int get maxCacheBytes => _limit;
  int get cachedBytes => _bytes;
  int get cachedSongCount => _entries.length;
  int get _fileCap => math.min(256 * _mb, _limit ~/ 2);

  List<CachedAudioEntry> get cachedEntries {
    final entries = _entries.values.toList()
      ..sort((a, b) => b.lastAccessedMs.compareTo(a.lastAccessedMs));
    return List.unmodifiable(
      entries.map((entry) => entry.snapshot(_file(entry.fileName).path)),
    );
  }

  Future<bool> deleteEntry(String hash, String quality) async {
    await init();
    if (_disposed || _clearing != null) return false;
    final key = _key(hash, quality);
    _jobs[key]?.cancel();
    final entry = _entries[key];
    if (entry == null || !_delete(_file(entry.fileName))) return false;
    _entries.remove(key);
    _bytes -= entry.sizeBytes;
    _save();
    notifyListeners();
    return true;
  }

  File _file(String name) => File('${_dir.path}${Platform.pathSeparator}$name');
  int _now() => _lastTime = math.max(
    _lastTime + 1,
    DateTime.now().millisecondsSinceEpoch,
  );

  Future<void> init() => _initialization ??= _init();

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    _smartFavorites = _prefs.getBool(_smartKey) ?? true;
    _enabled = _prefs.getBool(_enabledKey) ?? true;
    _prefetch = _prefs.getBool(_prefetchKey) ?? true;
    _wifiOnly = _prefs.getBool(_wifiKey) ?? false;
    final limit = _prefs.getInt(_limitKey);
    if (limit != null && limit > 0) _limit = limit;
    _dir = await _cacheDirProvider();
    await _dir.create(recursive: true);
    final index = _file('index.json');
    var repair = false;
    if (await index.exists()) {
      try {
        final raw = jsonDecode(await index.readAsString());
        if (raw is Map<String, dynamic>) {
          for (final item in raw.entries) {
            if (item.value case {
              'hash': String hash,
              'quality': String quality,
              'fileName': String name,
              'sizeBytes': int size,
              'lastAccessedMs': int time,
            }) {
              final key = _key(hash, quality);
              final stem = _stem(key);
              if (item.key != key ||
                  !_extensions.any((ext) => name == '$stem$ext') ||
                  size <= 0) {
                repair = true;
                continue;
              }
              final data = item.value as Map<String, dynamic>;
              String? string(String field) {
                final value = data[field];
                return value is String ? value : null;
              }

              final duration = data['durationMs'];
              final count = data['playCount'];
              final favorite = data['favorite'] == true;
              final synced = _favoriteIds?.contains(hash) ?? favorite;
              if (synced != favorite) repair = true;
              _entries[key] = _Entry(
                hash, quality, name, size, time,
                playCount: count is int && count > 0 ? count : 1,
                favorite: synced,
                title: string('title') ?? '',
                artist: string('artist') ?? '',
                album: string('album') ?? '',
                artworkUri: string('artworkUri'),
                albumId: string('albumId'),
                albumAudioId: string('albumAudioId'),
                durationMs: duration is int ? duration : 0,
              );
              _lastTime = math.max(_lastTime, time);
              _bytes += size;
            }
          }
        }
      } on FormatException {
        repair = true;
      }
    }
    _ready = true;
    _reconciliation = Future<void>(() => _reconcileDiskInBackground(repair));
    if (_disposed) return;
    _watchNetwork();
    notifyListeners();
  }

  Future<void> _reconcileDiskInBackground(bool changed) async {
    try {
      for (final item in _entries.entries.toList()) {
        if (_disposed || _clearing != null) return;
        final entry = item.value;
        final stat = await _file(entry.fileName).stat();
        if (_disposed || _clearing != null) return;
        if (_entries[item.key] != entry) continue;
        if (stat.type != FileSystemEntityType.file || stat.size != entry.sizeBytes) {
          _entries.remove(item.key);
          _bytes -= entry.sizeBytes;
          changed = true;
        }
      }
      if (_disposed || _clearing != null) return;
      if (changed || _bytes > _limit) {
        _evict();
        _save();
        notifyListeners();
      }
      // A download can publish while list() is yielding. Check live ownership
      // immediately before deletion, including open partial files.
      final keep = {for (final e in _entries.values) e.fileName};
      await for (final entity in _dir.list(followLinks: false)) {
        if (_disposed || _clearing != null) return;
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name == 'index.json' || keep.contains(name) ||
            _pending.any((job) => job.partPath == entity.path) ||
            _entries.values.any((e) => e.fileName == name)) continue;
        _delete(entity);
      }
    } on FileSystemException {
      // Hits independently validate files even if maintenance fails.
    }
  }

  void _watchNetwork() {
    // 只在真实设备且打开限制时订阅，处理下载途中 WiFi 切回流量的情况。
    if (_download != null) return;
    if (!_wifiOnly || !_enabled) {
      unawaited(_connectivity?.cancel().catchError((_) {}));
      _connectivity = null;
      return;
    }
    try {
      _connectivity ??= Connectivity().onConnectivityChanged.listen(
        (results) {
          if (_wifiOnly && !_hasWifiOrEthernet(results)) {
            _cancelWhere((_) => true);
          }
        },
        onError: (Object _) => _cancelWhere((_) => true),
      );
    } catch (_) {
      // 即使事件通道不可用，每次下载前仍会独立检查网络。
    }
  }

  bool _validFile(File file, int size) {
    try {
      return size > 0 && file.existsSync() && file.lengthSync() == size;
    } on FileSystemException {
      return false;
    }
  }

  bool _delete(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  // 同步提交小索引，让重命名、淘汰和清理之间没有异步写回竞态。
  void _save() {
    _saveTimer?.cancel();
    if (_clearing != null) return;
    final temp = _file('index.json.part.tmp');
    try {
      temp.writeAsStringSync(jsonEncode(_entries));
      temp.renameSync(_file('index.json').path);
    } on FileSystemException {
      _delete(temp);
    }
  }

  void _evict() {
    if (_bytes <= _limit) return;
    final oldest = _entries.entries.toList()
      ..sort((a, b) {
        final aPlaying = a.value.hash == _playingHash;
        final bPlaying = b.value.hash == _playingHash;
        if (aPlaying != bPlaying) return aPlaying ? 1 : -1;
        final rank = a.value.affinityScore.compareTo(b.value.affinityScore);
        if (rank != 0) return rank;
        return a.value.lastAccessedMs.compareTo(b.value.lastAccessedMs);
      });
    for (final item in oldest) {
      if (_bytes <= _limit) break;
      if (_delete(_file(item.value.fileName))) {
        _entries.remove(item.key);
        _bytes -= item.value.sizeBytes;
      }
    }
  }

  Future<void> setEnabled(bool value) async {
    await init();
    _enabled = value;
    if (!value) {
      _generation++;
      _cancelWhere((_) => true);
    }
    _watchNetwork();
    notifyListeners();
    await _prefs.setBool(_enabledKey, value);
  }

  Future<void> setPrefetchNextEnabled(bool value) async {
    await init();
    _prefetch = value;
    if (!value) _cancelWhere((job) => job.prefetch && !job.smart);
    notifyListeners();
    await _prefs.setBool(_prefetchKey, value);
  }

  Future<void> setSmartFavoriteCacheEnabled(bool value) async {
    await init();
    _smartFavorites = value;
    if (!value) {
      _generation++;
      _cancelWhere((job) => job.smart);
    }
    notifyListeners();
    await _prefs.setBool(_smartKey, value);
  }

  void syncFavoriteSongIds(Set<String> favoriteIds) {
    _favoriteIds = Set.of(favoriteIds);
    var changed = false;
    for (final entry in _entries.values) {
      final favorite = favoriteIds.contains(entry.hash);
      if (entry.favorite != favorite) {
        entry.favorite = favorite;
        changed = true;
      }
    }
    if (changed) {
      _scheduleSave();
      notifyListeners();
    }
  }

  Future<void> setWifiOnly(bool value) async {
    await init();
    _wifiOnly = value;
    if (value) _cancelWhere((_) => true);
    _watchNetwork();
    notifyListeners();
    await _prefs.setBool(_wifiKey, value);
  }

  Future<void> setMaxCacheBytes(int value) async {
    if (value <= 0) throw ArgumentError.value(value);
    await init();
    _limit = value;
    _evict();
    _save();
    notifyListeners();
    await _prefs.setInt(_limitKey, value);
  }

  File? _lookup(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    final file = _file(entry.fileName);
    if (_validFile(file, entry.sizeBytes)) return file;
    _entries.remove(key);
    _bytes -= entry.sizeBytes;
    _delete(file);
    _save();
    notifyListeners();
    return null;
  }

  Future<String?> resolveLocalAudioPath(String hash, String quality) async {
    if (!_ready) {
      try {
        await init();
      } catch (_) {
        return null;
      }
    }
    if (_disposed || !_enabled || _clearing != null) return null;
    final key = _key(hash, quality);
    final file = _lookup(key);
    if (file == null) return null;
    _recordAccess(_entries[key]!);
    return file.path;
  }

  void _recordAccess(_Entry entry) {
    entry.playCount++;
    entry.lastAccessedMs = _now();
    _scheduleSave();
    notifyListeners();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _save);
  }

  void _cancelWhere(bool Function(_Download) matches) {
    for (final job in _jobs.values.toList()) {
      if (matches(job)) job.cancel();
    }
  }

  Future<void> onPlaybackSourceStarted(Song song, String quality, String url) {
    return _schedule(song, quality, url, prefetch: false);
  }

  void onPlaybackSourceStopped(String hash) {
    _sourceRevision++;
    if (_playingHash == hash) _playingHash = null;
    _cancelWhere((job) => job.hash == hash && !job.finishing);
  }

  Future<void> prefetchNextSong(Song song, String quality, String url) {
    return _schedule(song, quality, url, prefetch: true);
  }

  Future<bool> _smartNetworkAllowed() async =>
      !_wifiOnly || await _checkWifi().timeout(const Duration(seconds: 5));

  bool get _canRunSmart =>
      !_disposed && _enabled && _smartFavorites && _clearing == null &&
      _bytes < (_limit * 0.85).round() && _jobs.isEmpty;

  bool _backfill(Song song, String quality) {
    if (!song.isOnline || song.id.isEmpty || song.title.isEmpty) return false;
    final key = _key(song.id, quality);
    final job = _jobs[key];
    if (job != null && job.song.title.isEmpty) job.song = song;
    final entry = _entries[key];
    if (entry == null || entry.title.isNotEmpty) return false;
    entry.updateMetadata(song);
    return true;
  }

  Future<int> runSmartFavoriteCache({
    required List<Song> candidates,
    required String quality,
    required Future<String?> Function(Song song, String quality) resolveUrl,
    int maxSongsPerRun = 6,
    Duration spacing = const Duration(milliseconds: 1200),
  }) async {
    if (_smartRunning || _clearing != null || quality.isEmpty) return 0;
    _smartRunning = true;
    final generation = _generation;
    bool available() => generation == _generation && _canRunSmart;
    var cached = 0;
    var attempts = 0;
    try {
      await init();
      if (_disposed || _clearing != null) return 0;
      var changed = false;
      for (final song in candidates) {
        if (_backfill(song, quality)) changed = true;
      }
      if (changed) {
        _save();
        notifyListeners();
      }
      if (!available() || !await _smartNetworkAllowed()) return 0;
      final seen = <String>{};
      for (final song in candidates) {
        if (!available() || attempts >= maxSongsPerRun) break;
        if (!song.isOnline || song.id.isEmpty || !seen.add(song.id)) continue;
        final key = _key(song.id, quality);
        if (_lookup(key) != null) continue;
        if (attempts > 0) await Future<void>.delayed(spacing);
        if (!available() || !await _smartNetworkAllowed()) break;
        if (!available() || _entries.containsKey(key)) continue;
        attempts++;
        try {
          final url = await resolveUrl(song, quality);
          if (!available()) break;
          if (url == null || _entries.containsKey(key)) continue;
          await _schedule(song, quality, url, prefetch: true, smart: true);
          if (_entries.containsKey(key)) cached++;
        } catch (_) {
          // A failed URL lookup should not affect playback or later songs.
        }
      }
    } catch (_) {
      // Storage and connectivity are best effort.
    } finally {
      _smartRunning = false;
    }
    return cached;
  }

  Future<void> _schedule(
    Song song,
    String quality,
    String url, {
    required bool prefetch,
    bool smart = false,
  }) async {
    if (!_ready) {
      try {
        final revision = _sourceRevision;
        await init();
        if (revision != _sourceRevision) return;
      } catch (_) {
        return;
      }
    }
    if (!_disposed && _clearing == null && _backfill(song, quality)) {
      _save();
      notifyListeners();
    }
    if (smart && !_canRunSmart) return;
    if (_disposed || !_enabled ||
        _clearing != null ||
        !song.isOnline ||
        song.id.isEmpty ||
        quality.isEmpty ||
        (prefetch && !smart && !_prefetch)) {
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      return;
    }
    final key = _key(song.id, quality);
    final existing = _jobs[key];
    if (prefetch) {
      _cancelWhere((job) => job.prefetch && job != existing);
    } else {
      _playingHash = song.id;
      _cancelWhere((job) => job.smart && job != existing);
      _cancelWhere((job) => !job.prefetch && job != existing && !job.finishing);
    }
    if (existing != null && !existing.cancelled) {
      if (!smart) existing.smart = false;
      if (!prefetch) existing.prefetch = false;
      return existing.done;
    }
    if (_lookup(key) != null) return;
    final job = _Download(song, prefetch, smart);
    _jobs[key] = job;
    _pending.add(job);
    job.done = _write(job, key, quality, uri).whenComplete(() {
      if (_jobs[key] == job) _jobs.remove(key);
      _pending.remove(job);
    });
    return job.done;
  }

  Future<void> _write(_Download job, String key, String quality, Uri uri) async {
    File? part;
    try {
      if (_wifiOnly && !await _checkWifi().timeout(const Duration(seconds: 5))) {
        return;
      }
      if (job.cancelled) return;
      final response = await (_download ?? job.open)(uri)
          .timeout(const Duration(seconds: 20));
      final expected = response.contentLength;
      if (job.cancelled || response.statusCode != 200 || expected > _fileCap) {
        return;
      }
      if (job.smart && _bytes + expected > _limit) return;
      final ext = _extensions.firstWhere(
        uri.path.toLowerCase().endsWith,
        orElse: () => '.audio',
      );
      final name = '${_stem(key)}$ext';
      part = _file('$name.part.${++_serial}');
      job.partPath = part.path;
      final output = await part.open(mode: FileMode.write);
      var bytes = 0;
      try {
        if (job.cancelled) return;
        final chunks = StreamIterator<List<int>>(response.body);
        job.iterator = chunks;
        while (await chunks.moveNext().timeout(const Duration(seconds: 20))) {
          if (job.cancelled) return;
          final chunk = chunks.current;
          bytes += chunk.length;
          if (job.smart && _bytes + bytes > _limit) return;
          if (bytes > _fileCap || (expected > 0 && bytes > expected)) return;
          await output.writeFrom(chunk);
          if (job.cancelled) return;
        }
        if (bytes == 0 || (expected > 0 && bytes != expected)) return;
        job.finishing = true;
      } finally {
        await output.close();
      }
      if (job.cancelled || bytes > _fileCap) return;
      if (job.smart && _bytes + bytes > _limit) return;
      part.renameSync(_file(name).path);
      part = null;
      var count = 0;
      var favorite = false;
      for (final entry in _entries.values) {
        if (entry.hash != job.hash) continue;
        count = math.max(count, entry.playCount);
        favorite = favorite || entry.favorite;
      }
      _entries[key] = _Entry(
        job.hash, quality, name, bytes, _now(),
        playCount: count + 1,
        favorite: _favoriteIds?.contains(job.hash) ?? favorite,
      )..updateMetadata(job.song);
      _bytes += bytes;
      _evict();
      _save();
      notifyListeners();
    } catch (_) {
      // 缓存失败不影响播放，也不将带签名的下载链接写入日志。
    } finally {
      job.client?.close(force: true);
      if (part != null) _delete(part);
      await job.iterator?.cancel().catchError((_) {});
    }
  }

  Future<void> clearCache() => _clearing ??= _clear().whenComplete(() {
    _clearing = null;
  });

  Future<void> _clear() async {
    _generation++;
    await init();
    _saveTimer?.cancel();
    _cancelWhere((_) => true);
    await _reconciliation;
    await Future.wait(_pending.map((job) => job.done));
    _entries.clear();
    _bytes = 0;
    var failed = false;
    await for (final entity in _dir.list(followLinks: false)) {
      if (entity is File && !_delete(entity)) failed = true;
    }
    notifyListeners();
    if (failed) throw FileSystemException('部分音频缓存正在使用');
  }

  // 在线命中已在 resolveLocalAudioPath 计次。浏览页直接播放文件，
  // 在实际装载成功时才计次，避免把整份队列都标成刚听过。
  void onFileSourceLoaded(Song song, String path) {
    if (_disposed || _clearing != null || !_ready) return;
    final local = normalizeLocalMediaPath(path);
    if (local == null || !local.startsWith(_dir.path)) return;
    for (final entry in _entries.values) {
      if (entry.hash != song.id || _file(entry.fileName).path != local) continue;
      if (song.isOnline) {
        if (_backfill(song, entry.quality)) {
          _save();
          notifyListeners();
        }
      } else {
        _playingHash = entry.hash;
        _recordAccess(entry);
      }
      return;
    }
  }

  void attachToPlayerProvider() {
    PlayerProvider.onFileSourceLoaded = onFileSourceLoaded;
    PlayerProvider.resolveLocalAudioPath = resolveLocalAudioPath;
    // 交叉淡化会提前查询下一首。仅在实际切换音源后变更 LRU 保护对象。
    PlayerProvider.onCachedSourceLoaded = (hash) {
      _playingHash = hash;
      _cancelWhere((job) => !job.prefetch && !job.finishing);
    };
    PlayerProvider.onPlaybackSourceStarted = onPlaybackSourceStarted;
    PlayerProvider.onPlaybackSourceStopped = onPlaybackSourceStopped;
    PlayerProvider.onSongUrlPrefetched = prefetchNextSong;
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    unawaited(_connectivity?.cancel().catchError((_) {}));
    _cancelWhere((_) => true);
    super.dispose();
  }
}
