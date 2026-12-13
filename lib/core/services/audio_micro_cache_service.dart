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

const _mb = 1024 * 1024;
const kAudioMicroCacheLimitOptions = <int>[
  256 * _mb,
  512 * _mb,
  1024 * _mb,
  2048 * _mb,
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

class _Entry {
  _Entry(
    this.hash,
    this.quality,
    this.fileName,
    this.sizeBytes,
    this.lastAccessedMs,
  );

  final String hash;
  final String quality;
  final String fileName;
  final int sizeBytes;
  int lastAccessedMs;

  Map<String, Object> toJson() => {
    'hash': hash,
    'quality': quality,
    'fileName': fileName,
    'sizeBytes': sizeBytes,
    'lastAccessedMs': lastAccessedMs,
  };
}

class _Download {
  _Download(this.hash, this.prefetch);

  final String hash;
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
  int get _fileCap => math.min(160 * _mb, _limit ~/ 2);

  File _file(String name) => File('${_dir.path}${Platform.pathSeparator}$name');
  int _now() => _lastTime = math.max(
    _lastTime + 1,
    DateTime.now().millisecondsSinceEpoch,
  );

  Future<void> init() => _initialization ??= _init();

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    _enabled = _prefs.getBool(_enabledKey) ?? true;
    _prefetch = _prefs.getBool(_prefetchKey) ?? true;
    _wifiOnly = _prefs.getBool(_wifiKey) ?? false;
    final limit = _prefs.getInt(_limitKey);
    if (limit != null && limit > 0) _limit = limit;
    _dir = await _cacheDirProvider();
    await _dir.create(recursive: true);
    final index = _file('index.json');
    final keep = <String>{'index.json'};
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
                  !_validFile(_file(name), size)) {
                continue;
              }
              _entries[key] = _Entry(hash, quality, name, size, time);
              _lastTime = math.max(_lastTime, time);
              _bytes += size;
              keep.add(name);
            }
          }
        }
      } on FormatException {
        // 损坏的索引无法证明音质，丢弃孤立文件。
      }
    }
    await for (final entity in _dir.list(followLinks: false)) {
      if (entity is File && !keep.contains(entity.uri.pathSegments.last)) {
        _delete(entity);
      }
    }
    _evict();
    if (_entries.isNotEmpty || index.existsSync()) _save();
    _watchNetwork();
    notifyListeners();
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
    if (!value) _cancelWhere((_) => true);
    _watchNetwork();
    notifyListeners();
    await _prefs.setBool(_enabledKey, value);
  }

  Future<void> setPrefetchNextEnabled(bool value) async {
    await init();
    _prefetch = value;
    if (!value) _cancelWhere((job) => job.prefetch);
    notifyListeners();
    await _prefs.setBool(_prefetchKey, value);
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
    if (!_enabled || _clearing != null) return null;
    final key = _key(hash, quality);
    final file = _lookup(key);
    if (file == null) return null;
    _entries[key]!.lastAccessedMs = _now();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _save);
    return file.path;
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
    if (_playingHash == hash) _playingHash = null;
    _cancelWhere((job) => job.hash == hash && !job.finishing);
  }

  Future<void> prefetchNextSong(Song song, String quality, String url) {
    return _schedule(song, quality, url, prefetch: true);
  }

  Future<void> _schedule(
    Song song,
    String quality,
    String url, {
    required bool prefetch,
  }) async {
    if (!_enabled ||
        _clearing != null ||
        !song.isOnline ||
        song.id.isEmpty ||
        quality.isEmpty ||
        (prefetch && !_prefetch)) {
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
      _cancelWhere((job) => !job.prefetch && job != existing && !job.finishing);
    }
    if (existing != null && !existing.cancelled) {
      if (!prefetch) existing.prefetch = false;
      return existing.done;
    }
    if (_lookup(key) != null) return;
    final job = _Download(song.id, prefetch);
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
      final ext = _extensions.firstWhere(
        uri.path.toLowerCase().endsWith,
        orElse: () => '.audio',
      );
      final name = '${_stem(key)}$ext';
      part = _file('$name.part.${++_serial}');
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
      part.renameSync(_file(name).path);
      part = null;
      _entries[key] = _Entry(job.hash, quality, name, bytes, _now());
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
    await init();
    _saveTimer?.cancel();
    _cancelWhere((_) => true);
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

  void attachToPlayerProvider() {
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
    _saveTimer?.cancel();
    unawaited(_connectivity?.cancel().catchError((_) {}));
    _cancelWhere((_) => true);
    super.dispose();
  }
}
