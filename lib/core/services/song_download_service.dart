import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/song.dart';
import '../../providers/library_provider.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import '../../services/kugou_api/kugou_models.dart';
import '../utils/app_toast.dart';
import 'song_cover_saver.dart';

/// 下载音质候选项描述
class DownloadQualityOption {
  final String quality;
  final String title;
  final String subtitle;
  final String badge;

  const DownloadQualityOption({
    required this.quality,
    required this.title,
    required this.subtitle,
    required this.badge,
  });
}

/// 下载偏好配置（由音质选择弹窗返回）
class DownloadChoice {
  final String quality;
  final bool saveLyric;
  final bool saveCover;
  final bool skipExisting;

  const DownloadChoice({
    required this.quality,
    required this.saveLyric,
    required this.saveCover,
    this.skipExisting = true,
  });
}

/// 内部单曲下载结果（区分成功、跳过已存在、取消与具体错误）
class _SingleDownloadResult {
  final bool ok;
  final bool skipped;
  final String? errorMessage;
  final String? qualityBadge;
  final String? savedLocation;

  const _SingleDownloadResult({
    required this.ok,
    this.skipped = false,
    this.errorMessage,
    this.qualityBadge,
    this.savedLocation,
  });
}

/// 实时下载进度状态快照
class DownloadProgressState {
  final String title;
  final String artist;
  final String statusText;
  final String qualityBadge;
  final int receivedBytes;
  final int totalBytes;
  final int currentIndex;
  final int totalCount;
  final int successCount;
  final int failedCount;
  final int skippedCount;
  final List<Song> failedSongs;
  final bool isCompleted;
  final bool isCancelled;

  const DownloadProgressState({
    required this.title,
    required this.artist,
    required this.statusText,
    this.qualityBadge = '',
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.currentIndex = 1,
    this.totalCount = 1,
    this.successCount = 0,
    this.failedCount = 0,
    this.skippedCount = 0,
    this.failedSongs = const [],
    this.isCompleted = false,
    this.isCancelled = false,
  });

  double? get fileProgress =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  double get batchProgress => totalCount > 0
      ? ((successCount + failedCount + skippedCount) / totalCount).clamp(
          0.0,
          1.0,
        )
      : 0.0;

  DownloadProgressState copyWith({
    String? title,
    String? artist,
    String? statusText,
    String? qualityBadge,
    int? receivedBytes,
    int? totalBytes,
    int? currentIndex,
    int? totalCount,
    int? successCount,
    int? failedCount,
    int? skippedCount,
    List<Song>? failedSongs,
    bool? isCompleted,
    bool? isCancelled,
  }) {
    return DownloadProgressState(
      title: title ?? this.title,
      artist: artist ?? this.artist,
      statusText: statusText ?? this.statusText,
      qualityBadge: qualityBadge ?? this.qualityBadge,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      currentIndex: currentIndex ?? this.currentIndex,
      totalCount: totalCount ?? this.totalCount,
      successCount: successCount ?? this.successCount,
      failedCount: failedCount ?? this.failedCount,
      skippedCount: skippedCount ?? this.skippedCount,
      failedSongs: failedSongs ?? this.failedSongs,
      isCompleted: isCompleted ?? this.isCompleted,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }
}

/// 歌曲音频下载与保存服务（支持五档音质、偏好持久化、去重跳过、并发批量下载、失败重试、实时进度与自动刷新曲库）
class SongDownloadService {
  const SongDownloadService._();

  static const MethodChannel _channel =
      MethodChannel('com.md3music.md3music/image_saver');

  /// 复用单一 Dio 连接池，避免批量下载每首歌泄漏连接与丢失 Keep-Alive
  static final Dio _downloadDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 6),
    ),
  );

  /// 批量下载最大并发数（2 路兼顾速度与服务端限流安全）
  static const int batchConcurrency = 2;

  /// 进度条 UI 刷新最小节流间隔，避免高速下载时每个 TCP 分片都触发重绘
  static const Duration _progressThrottle = Duration(milliseconds: 80);

  /// 本地持久化偏好键
  static const String _prefQualityKey = 'tianle_download_quality';
  static const String _prefSaveLyricKey = 'tianle_download_save_lyric';
  static const String _prefSaveCoverKey = 'tianle_download_save_cover';
  static const String _prefSkipExistingKey = 'tianle_download_skip_existing';

  static bool _prefsLoaded = false;

  /// 正在下载中的歌曲 ID 集合，避免重复点击多次下载
  static final Set<String> _downloadingIds = <String>{};

  // 不同歌曲 ID 可能生成同一文件名，每个主名只保留队尾的完成信号。
  static final Map<String, Future<void>> _stemLocks = {};

  @visibleForTesting
  static Future<T> withStemLock<T>(String stem, Future<T> Function() run) async {
    final key = stem.toLowerCase();
    final previous = _stemLocks[key];
    final done = Completer<void>();
    _stemLocks[key] = done.future;
    try {
      if (previous != null) await previous;
      return await run();
    } finally {
      if (identical(_stemLocks[key], done.future)) _stemLocks.remove(key);
      done.complete();
    }
  }

  /// 记录用户上次选择的下载音质（默认无损音质）
  static String _lastSelectedQuality = KugouQuality.lossless;

  /// 记录用户是否希望下载时同时保存同名 .lrc 歌词（默认开启）
  static bool _lastSaveLyric = true;

  /// 记录用户是否希望下载时同时保存高清封面到相册（默认关闭）
  static bool _lastSaveCover = false;

  /// 记录用户是否跳过已存在的同名歌曲（默认开启，避免重复生成 (1).flac）
  static bool _lastSkipExisting = true;

  static String get lastSelectedQuality => _lastSelectedQuality;
  static bool get lastSaveLyric => _lastSaveLyric;
  static bool get lastSaveCover => _lastSaveCover;
  static bool get lastSkipExisting => _lastSkipExisting;

  /// 从 SharedPreferences 加载持久化的下载偏好（仅首次加载）
  static Future<void> loadPreferences() async {
    if (_prefsLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedQuality = prefs.getString(_prefQualityKey);
      if (savedQuality != null &&
          qualityOptions.any((o) => o.quality == savedQuality)) {
        _lastSelectedQuality = savedQuality;
      }
      _lastSaveLyric = prefs.getBool(_prefSaveLyricKey) ?? _lastSaveLyric;
      _lastSaveCover = prefs.getBool(_prefSaveCoverKey) ?? _lastSaveCover;
      _lastSkipExisting =
          prefs.getBool(_prefSkipExistingKey) ?? _lastSkipExisting;
      _prefsLoaded = true;
    } catch (e) {
      debugPrint('[SongDownloadService] 加载下载偏好失败: $e');
    }
  }

  /// 持久化用户的下载音质与附带选项偏好
  static Future<void> savePreferences(DownloadChoice choice) async {
    _lastSelectedQuality = choice.quality;
    _lastSaveLyric = choice.saveLyric;
    _lastSaveCover = choice.saveCover;
    _lastSkipExisting = choice.skipExisting;
    _prefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefQualityKey, choice.quality);
      await prefs.setBool(_prefSaveLyricKey, choice.saveLyric);
      await prefs.setBool(_prefSaveCoverKey, choice.saveCover);
      await prefs.setBool(_prefSkipExistingKey, choice.skipExisting);
    } catch (e) {
      debugPrint('[SongDownloadService] 保存下载偏好失败: $e');
    }
  }

  /// 测试辅助：重置内存中的下载偏好缓存
  @visibleForTesting
  static void resetPreferencesForTest() {
    _prefsLoaded = false;
    _lastSelectedQuality = KugouQuality.lossless;
    _lastSaveLyric = true;
    _lastSaveCover = false;
    _lastSkipExisting = true;
  }

  /// 可选下载音质档位列表（从高到低排列）
  static const List<DownloadQualityOption> qualityOptions = [
    DownloadQualityOption(
      quality: KugouQuality.viperTape,
      title: '蝰蛇母带',
      subtitle: '超清母带重制音质 · FLAC',
      badge: 'MASTER',
    ),
    DownloadQualityOption(
      quality: KugouQuality.hires,
      title: 'Hi-Res 音质',
      subtitle: '高解析度无损音频 · 24bit FLAC',
      badge: 'Hi-Res',
    ),
    DownloadQualityOption(
      quality: KugouQuality.lossless,
      title: '无损音质',
      subtitle: 'CD 级无损音频 · 16bit FLAC',
      badge: 'SQ',
    ),
    DownloadQualityOption(
      quality: KugouQuality.high,
      title: '高品质',
      subtitle: '320kbps 高码率 · MP3',
      badge: 'HQ',
    ),
    DownloadQualityOption(
      quality: KugouQuality.standard,
      title: '标准音质',
      subtitle: '128kbps 标准音质 · MP3',
      badge: 'STD',
    ),
  ];

  /// 净化文件名中不合法的操作系统字符
  static String sanitizeFileName(String name) {
    return name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// 生成音频与同名歌词共用的文件主名（不含扩展名）
  static String buildFileStem(Song song) {
    final cleanArtist = sanitizeFileName(song.artist);
    final cleanTitle = sanitizeFileName(song.title);
    if (cleanArtist.isNotEmpty) {
      return '$cleanArtist - $cleanTitle';
    }
    return cleanTitle.isNotEmpty ? cleanTitle : sanitizeFileName(song.id);
  }

  static const _audioExtensions = ['flac', 'mp3', 'm4a', 'wav', 'ogg'];

  static Future<bool> _hasFile(
    Directory dir,
    String stem,
    Iterable<String> extensions,
  ) async {
    final path = '${dir.path}${Platform.pathSeparator}$stem';
    for (final ext in extensions) {
      if (await File('$path.$ext').exists()) return true;
    }
    return false;
  }

  /// 仅探测文件，不创建占位文件。不同音质的音频也不能共用同一个歌词文件。
  static Future<String> resolveUniqueFileStem(
    Directory dir,
    String baseStem,
    String ext,
  ) async {
    final extensions = {ext, ..._audioExtensions, 'lrc'};
    var candidate = baseStem;
    for (var i = 2; await _hasFile(dir, candidate, extensions); i++) {
      candidate = '$baseStem ($i)';
    }
    return candidate;
  }

  static Future<bool> _androidAudioExists(String stem) async {
    final exists = await _channel.invokeMethod<bool>('audioExists', {
      'stem': stem,
    });
    return exists == true;
  }

  // Android 公共目录由 MediaStore 管理，不能直接用 File.exists 探测。
  static Future<String> _resolveAndroidStem(String stem, String ext) async {
    // 与 ImageSaverPlugin 的 90 字符上限一致，预留序号和扩展名。
    for (var i = 1; ; i++) {
      final suffix = i == 1 ? '' : ' ($i)';
      final limit = 90 - ext.length - 1 - suffix.length;
      final base = stem.length > limit ? stem.substring(0, limit) : stem;
      final candidate = '$base$suffix';
      if (!await _androidAudioExists(candidate)) return candidate;
    }
  }

  /// 可直接写入的目录。Android 仅在系统音乐库保存失败时写入这里。
  static Future<Directory> _localMusicDirectory() async {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      return Directory('$userProfile\\Music\\桃音');
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final dirs = await getExternalStorageDirectories(
        type: StorageDirectory.music,
      );
      if (dirs != null && dirs.isNotEmpty) return dirs.first;
    }
    return getApplicationDocumentsDirectory();
  }

  /// 检查当前及历史下载目录下是否已存在同名音频。
  static Future<bool> isSongAlreadyDownloaded(Song song) async {
    final stem = buildFileStem(song);
    if (stem.isEmpty) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android &&
          await _androidAudioExists(stem)) {
        return true;
      }
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final userProfile = Platform.environment['USERPROFILE'] ?? '';
        if (userProfile.isEmpty) return false;
        for (final name in const ['桃音', '桃音TaoTone', '天乐']) {
          final musicDir = Directory('$userProfile\\Music\\$name');
          if (!await musicDir.exists()) continue;
          if (await _hasFile(musicDir, stem, _audioExtensions)) return true;
        }
      } else {
        final dir = await _localMusicDirectory();
        return await _hasFile(dir, stem, _audioExtensions);
      }
    } catch (e) {
      debugPrint('[SongDownloadService] 检查已下载文件失败: $e');
    }
    return false;
  }

  /// 先在目标目录完成复制，再通过同目录重命名提交完整文件。
  @visibleForTesting
  static Future<void> saveAudioAtomically(
    File source,
    Directory dir,
    String fileName,
  ) async {
    await dir.create(recursive: true);
    final prefix = '${dir.path}${Platform.pathSeparator}';
    final partial = File(
      '$prefix.$fileName.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await source.copy(partial.path);
      await partial.rename('$prefix$fileName');
    } catch (_) {
      try {
        if (await partial.exists()) await partial.delete();
      } on FileSystemException catch (e) {
        debugPrint('[SongDownloadService] 清理未完成的音频文件失败: $e');
      }
      rethrow;
    }
  }

  /// 格式化文件大小展示
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// 判断歌曲是否可下载（非纯本地文件）
  static bool isDownloadable(Song song) {
    return song.isOnline || song.localPath == null || song.localPath!.isEmpty;
  }

  /// 弹出单曲下载音质选择对话框，用户选择后弹出实时进度并开始下载
  static Future<void> showDownloadQualityDialog(
    BuildContext context,
    Song song,
  ) async {
    if (!isDownloadable(song)) {
      showToast('该歌曲已是本地歌曲，无需下载');
      return;
    }

    if (_downloadingIds.contains(song.id)) {
      showToast('《${song.title}》正在下载中，请勿重复操作');
      return;
    }

    final artistText = song.artist.isEmpty ? '未知歌手' : song.artist;
    final choice = await _pickDownloadChoice(
      context,
      headerSubtitle: '${song.displayName} - $artistText',
    );
    if (choice == null || !context.mounted) return;

    await _runWithProgressDialog(
      context,
      songs: [song],
      choice: choice,
    );
  }

  /// 弹出歌单/收藏批量下载对话框：先选曲，再选音质，随后顺序下载并实时显示进度
  static Future<void> showBatchDownloadDialog(
    BuildContext context,
    List<Song> songs, {
    String? playlistTitle,
  }) async {
    final downloadable = songs.where(isDownloadable).toList();
    if (downloadable.isEmpty) {
      showToast('当前列表没有可下载的在线歌曲');
      return;
    }

    final selectedSongs = await showDialog<List<Song>>(
      context: context,
      builder: (dialogContext) => _BatchSongPickerDialog(
        songs: downloadable,
        playlistTitle: playlistTitle,
      ),
    );
    if (selectedSongs == null || selectedSongs.isEmpty || !context.mounted) {
      return;
    }

    final choice = await _pickDownloadChoice(
      context,
      headerTitle: '选择批量下载音质',
      headerSubtitle: '已选择 ${selectedSongs.length} 首歌曲',
    );
    if (choice == null || !context.mounted) return;

    await _runWithProgressDialog(
      context,
      songs: selectedSongs,
      choice: choice,
    );
  }

  /// 弹出音质与附带选项（歌词/封面/去重）选择弹窗
  static Future<DownloadChoice?> _pickDownloadChoice(
    BuildContext context, {
    String headerTitle = '选择下载音质',
    required String headerSubtitle,
  }) async {
    await loadPreferences();
    if (!context.mounted) return null;

    bool saveLyric = _lastSaveLyric;
    bool saveCover = _lastSaveCover;
    bool skipExisting = _lastSkipExisting;

    final result = await showDialog<DownloadChoice>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colorScheme = theme.colorScheme;
        final textTheme = theme.textTheme;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              backgroundColor: colorScheme.surfaceContainerLow,
              elevation: 6,
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              headerTitle,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: '关闭',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          headerSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final option in qualityOptions) ...[
                        _DownloadQualityTile(
                          option: option,
                          isSelected: option.quality == _lastSelectedQuality,
                          onTap: () => Navigator.of(dialogContext).pop(
                            DownloadChoice(
                              quality: option.quality,
                              saveLyric: saveLyric,
                              saveCover: saveCover,
                              skipExisting: skipExisting,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              title: Text(
                                '跳过已下载的同名歌曲',
                                style: textTheme.bodySmall,
                              ),
                              value: skipExisting,
                              onChanged: (v) {
                                setDialogState(() => skipExisting = v ?? true);
                              },
                            ),
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              title: Text(
                                '同时保存同名歌词 (.lrc)',
                                style: textTheme.bodySmall,
                              ),
                              value: saveLyric,
                              onChanged: (v) {
                                setDialogState(() => saveLyric = v ?? true);
                              },
                            ),
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              title: Text(
                                '同时保存高清封面到相册',
                                style: textTheme.bodySmall,
                              ),
                              value: saveCover,
                              onChanged: (v) {
                                setDialogState(() => saveCover = v ?? false);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          '注：若歌曲无所选高音质音源，将自动降级为最高可用音质下载，并自动刷新本地音乐库',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.75,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result != null) {
      await savePreferences(result);
    }
    return result;
  }

  /// 启动实时进度弹窗并执行单曲或批量（支持 2 路并发与失败一键重试）下载任务
  static Future<void> _runWithProgressDialog(
    BuildContext context, {
    required List<Song> songs,
    required DownloadChoice choice,
  }) async {
    LibraryProvider? libraryProvider;
    try {
      libraryProvider = Provider.of<LibraryProvider>(context, listen: false);
    } catch (_) {}

    var currentBatch = List<Song>.of(songs);
    final first = currentBatch.first;
    final progressNotifier = ValueNotifier<DownloadProgressState>(
      DownloadProgressState(
        title: first.displayName,
        artist: first.artist.isEmpty ? '未知歌手' : first.artist,
        statusText: '准备下载…',
        currentIndex: 1,
        totalCount: currentBatch.length,
      ),
    );

    var cancelled = false;
    var dialogOpen = true;
    BuildContext? activeDialogContext;
    final activeCancelTokens = <CancelToken>{};
    Completer<bool>? retryCompleter;

    void requestCancel() {
      cancelled = true;
      for (final token in List<CancelToken>.of(activeCancelTokens)) {
        if (!token.isCancelled) {
          token.cancel('用户取消下载');
        }
      }
      progressNotifier.value = progressNotifier.value.copyWith(
        isCancelled: true,
        statusText: '正在取消…',
      );
    }

    // 弹出进度窗（不阻塞后台下载协程）
    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        activeDialogContext = dialogContext;
        return _DownloadProgressDialog(
          progress: progressNotifier,
          onBackground: () {
            dialogOpen = false;
            Navigator.of(dialogContext).pop();
            showToast('已切换至后台下载，完成后将提示');
          },
          onCancel: () {
            requestCancel();
            dialogOpen = false;
            Navigator.of(dialogContext).pop();
          },
          onRetryFailed: () {
            if (retryCompleter != null && !retryCompleter!.isCompleted) {
              retryCompleter!.complete(true);
            }
          },
          onClose: () {
            if (retryCompleter != null && !retryCompleter!.isCompleted) {
              retryCompleter!.complete(false);
            }
            dialogOpen = false;
            Navigator.of(dialogContext).pop();
          },
        );
      },
    ).whenComplete(() {
      dialogOpen = false;
      activeDialogContext = null;
      if (retryCompleter != null && !retryCompleter!.isCompleted) {
        retryCompleter!.complete(false);
      }
    });

    while (true) {
      cancelled = false;
      int successCount = 0;
      int failedCount = 0;
      int skippedCount = 0;
      int startedCount = 0;
      String? lastErrorMessage;
      String lastSuccessBadge = '';
      final savedLocations = <String>{};
      final failedSongs = <Song>[];
      var lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);
      var lastStatusText = '';

      final batchFirst = currentBatch.first;
      progressNotifier.value = DownloadProgressState(
        title: batchFirst.displayName,
        artist: batchFirst.artist.isEmpty ? '未知歌手' : batchFirst.artist,
        statusText: '准备下载…',
        currentIndex: 1,
        totalCount: currentBatch.length,
      );

      final workerCount = currentBatch.length > 1
          ? (currentBatch.length < batchConcurrency
                ? currentBatch.length
                : batchConcurrency)
          : 1;

      var cursor = 0;

      Future<void> runWorker() async {
        while (!cancelled) {
          final index = cursor++;
          if (index >= currentBatch.length) break;

          final song = currentBatch[index];
          final token = CancelToken();
          activeCancelTokens.add(token);
          startedCount++;
          final displayIndex = startedCount > currentBatch.length
              ? currentBatch.length
              : startedCount;

          progressNotifier.value = progressNotifier.value.copyWith(
            title: song.displayName,
            artist: song.artist.isEmpty ? '未知歌手' : song.artist,
            statusText: '正在获取下载地址…',
            qualityBadge: '',
            receivedBytes: 0,
            totalBytes: 0,
            currentIndex: displayIndex,
            totalCount: currentBatch.length,
            successCount: successCount,
            failedCount: failedCount,
            skippedCount: skippedCount,
          );

          final result = await _downloadSongInternal(
            song,
            preferredQuality: choice.quality,
            saveLyric: choice.saveLyric,
            saveCover: choice.saveCover,
            skipExisting: choice.skipExisting,
            contextForCover: context.mounted ? context : null,
            cancelToken: token,
            silentToast: true,
            autoRefreshLibrary: false,
            onProgress: (received, total, statusText, qualityBadge) {
              if (cancelled) return;
              final now = DateTime.now();
              final statusChanged = statusText != lastStatusText;
              final isFinishedBytes = total > 0 && received >= total;
              if (!statusChanged &&
                  !isFinishedBytes &&
                  now.difference(lastProgressEmit) < _progressThrottle) {
                return;
              }
              lastProgressEmit = now;
              lastStatusText = statusText;
              progressNotifier.value = progressNotifier.value.copyWith(
                title: song.displayName,
                artist: song.artist.isEmpty ? '未知歌手' : song.artist,
                receivedBytes: received,
                totalBytes: total,
                statusText: statusText,
                qualityBadge:
                    qualityBadge ?? progressNotifier.value.qualityBadge,
              );
            },
          );

          activeCancelTokens.remove(token);

          // 取消可能发生在音频已写入、仍在保存歌词或封面时。
          if (result.skipped) {
            skippedCount++;
          } else if (result.ok) {
            successCount++;
            final location = result.savedLocation;
            if (location != null) savedLocations.add(location);
            if (result.qualityBadge != null &&
                result.qualityBadge!.isNotEmpty) {
              lastSuccessBadge = result.qualityBadge!;
            }
          } else if (!cancelled) {
            failedCount++;
            failedSongs.add(song);
            if (result.errorMessage != null &&
                result.errorMessage!.isNotEmpty) {
              lastErrorMessage = result.errorMessage;
            }
          }

          progressNotifier.value = progressNotifier.value.copyWith(
            successCount: successCount,
            failedCount: failedCount,
            skippedCount: skippedCount,
          );
          if (cancelled) break;
        }
      }

      await Future.wait(List.generate(workerCount, (_) => runWorker()));
      activeCancelTokens.clear();

      final locations = savedLocations.join('、');
      final locationInfo = locations.isEmpty ? '' : '（$locations）';
      final summaryText = cancelled
          ? '已取消下载，已保存 $successCount 首'
                '${skippedCount > 0 ? '，跳过 $skippedCount 首' : ''}'
          : (currentBatch.length == 1
                ? (skippedCount == 1
                      ? '本地已存在同名歌曲，已跳过'
                      : (successCount == 1
                            ? '下载完成'
                            : (lastErrorMessage ?? '下载失败')))
                : '批量下载完成：成功 $successCount 首'
                      '${skippedCount > 0 ? '，跳过 $skippedCount 首' : ''}'
                      '${failedCount > 0 ? '，失败 $failedCount 首' : ''}');

      progressNotifier.value = progressNotifier.value.copyWith(
        isCompleted: true,
        isCancelled: cancelled,
        failedSongs: List<Song>.unmodifiable(failedSongs),
        statusText: summaryText,
      );

      // 至少成功下载 1 首时自动刷新本地曲库，让歌曲立即可见
      if (successCount > 0 && libraryProvider != null) {
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 600), () async {
            try {
              await libraryProvider?.loadLocalMusic();
            } catch (e) {
              debugPrint('[SongDownloadService] 自动刷新本地曲库失败: $e');
            }
          }),
        );
      }

      if (cancelled) {
        showToast('$summaryText$locationInfo');
      } else if (currentBatch.length > 1) {
        showToast('$summaryText$locationInfo', long: true);
      } else if (skippedCount == 1) {
        showToast('《${batchFirst.title}》本地已存在，已跳过下载');
      } else if (successCount == 1) {
        final badge = lastSuccessBadge.isNotEmpty
            ? lastSuccessBadge
            : progressNotifier.value.qualityBadge;
        final qPart = badge.isNotEmpty ? '[$badge]' : '';
        showToast('《${batchFirst.title}》${qPart}已保存至 $locations', long: true);
      } else {
        // 单曲下载失败时弹出具体原因，避免闪关后不知原因
        showToast(
          lastErrorMessage ?? '下载《${batchFirst.title}》失败',
          long: true,
        );
      }

      // 存在失败歌曲且弹窗仍开着时，停留供用户一键重试；否则延迟自动关闭
      if (!cancelled && failedSongs.isNotEmpty && dialogOpen) {
        final completer = Completer<bool>();
        retryCompleter = completer;
        final shouldRetry = await completer.future;
        retryCompleter = null;
        if (shouldRetry && dialogOpen) {
          currentBatch = List<Song>.of(failedSongs);
          continue;
        }
      } else if (dialogOpen) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        final ctxToClose = activeDialogContext;
        if (dialogOpen && ctxToClose != null && ctxToClose.mounted) {
          Navigator.of(ctxToClose).pop();
        }
      }
      break;
    }

    await dialogFuture;
    progressNotifier.dispose();
  }

  /// 下载单首歌曲到本地音乐库，返回是否成功
  static Future<bool> downloadSong(
    Song song, {
    String? preferredQuality,
    bool saveLyric = false,
    bool saveCover = false,
    bool skipExisting = false,
    BuildContext? contextForCover,
    CancelToken? cancelToken,
    bool silentToast = false,
    bool autoRefreshLibrary = true,
    void Function(
      int received,
      int total,
      String statusText,
      String? qualityBadge,
    )?
    onProgress,
  }) async {
    final result = await _downloadSongInternal(
      song,
      preferredQuality: preferredQuality,
      saveLyric: saveLyric,
      saveCover: saveCover,
      skipExisting: skipExisting,
      contextForCover: contextForCover,
      cancelToken: cancelToken,
      silentToast: silentToast,
      autoRefreshLibrary: autoRefreshLibrary,
      onProgress: onProgress,
    );
    return result.ok || result.skipped;
  }

  /// 内部单曲下载核心实现，返回结构化结果以便批量进度与失败重试展示具体原因
  static Future<_SingleDownloadResult> _downloadSongInternal(
    Song song, {
    String? preferredQuality,
    bool saveLyric = false,
    bool saveCover = false,
    bool skipExisting = false,
    BuildContext? contextForCover,
    CancelToken? cancelToken,
    bool silentToast = false,
    bool autoRefreshLibrary = true,
    void Function(
      int received,
      int total,
      String statusText,
      String? qualityBadge,
    )?
    onProgress,
  }) async {
    if (!isDownloadable(song)) {
      const msg = '该歌曲已是本地歌曲，无需下载';
      if (!silentToast) showToast(msg);
      return const _SingleDownloadResult(ok: false, errorMessage: msg);
    }

    if (_downloadingIds.contains(song.id)) {
      final msg = '《${song.title}》正在下载中，请勿重复操作';
      if (!silentToast) showToast(msg);
      return _SingleDownloadResult(ok: false, errorMessage: msg);
    }

    _downloadingIds.add(song.id);
    File? tempFile;

    _SingleDownloadResult skipped() {
      onProgress?.call(1, 1, '本地已存在，已跳过', null);
      if (!silentToast) showToast('《${song.title}》已存在于本地音乐库，跳过下载');
      return const _SingleDownloadResult(ok: true, skipped: true);
    }

    try {
      await loadPreferences();

      if (skipExisting && await isSongAlreadyDownloaded(song)) {
        return skipped();
      }

      if (cancelToken?.isCancelled == true) {
        return const _SingleDownloadResult(ok: false);
      }

      final targetQuality = preferredQuality ?? _lastSelectedQuality;
      final targetLabel = KugouQuality.labelOf(targetQuality);
      onProgress?.call(0, 0, '正在获取 [$targetLabel] 下载地址…', targetLabel);
      if (!silentToast) showToast('正在获取《${song.title}》[$targetLabel]下载地址…');

      final playUrl = await KugouApiClient().getSongUrlWithFallback(
        song.id,
        quality: targetQuality,
        albumId: song.albumId,
        albumAudioId: song.albumAudioId,
      );

      if (cancelToken?.isCancelled == true) {
        return const _SingleDownloadResult(ok: false);
      }

      if (playUrl == null || playUrl.url.isEmpty) {
        final msg = '获取《${song.title}》下载链接失败（可能需要 VIP 或暂无版权）';
        onProgress?.call(0, 0, '获取下载链接失败（可能需要 VIP 或暂无版权）', null);
        if (!silentToast) showToast(msg);
        return _SingleDownloadResult(ok: false, errorMessage: msg);
      }

      // 根据实际获取到的音质或 URL 决定文件扩展名
      String ext = 'mp3';
      final urlLower = playUrl.url.toLowerCase();
      if (playUrl.quality == KugouQuality.lossless ||
          playUrl.quality == KugouQuality.hires ||
          playUrl.quality == KugouQuality.viperTape ||
          urlLower.contains('.flac')) {
        ext = 'flac';
      } else if (urlLower.contains('.m4a') || urlLower.contains('.aac')) {
        ext = 'm4a';
      }

      final stem = buildFileStem(song);
      final fileName = '$stem.$ext';

      final actualLabel = KugouQuality.labelOf(playUrl.quality);
      final sizeInfo = playUrl.fileSize > 0
          ? ' (${formatBytes(playUrl.fileSize)})'
          : '';
      final startStatus = playUrl.quality != targetQuality
          ? '[$targetLabel] 不可用，已切换为 [$actualLabel] 下载…'
          : '正在下载 [$actualLabel]$sizeInfo…';
      onProgress?.call(0, playUrl.fileSize, startStatus, actualLabel);

      if (!silentToast) {
        if (playUrl.quality != targetQuality) {
          showToast(
            '所选[$targetLabel]不可用，已自动切换为[$actualLabel]下载《${song.title}》$sizeInfo…',
          );
        } else {
          showToast('开始下载《${song.title}》[$actualLabel]$sizeInfo…');
        }
      }

      // 下载到临时文件（复用全局 Dio 连接池，带实时进度回调和取消令牌）
      final tempDir = await getTemporaryDirectory();
      tempFile = File(
        '${tempDir.path}${Platform.pathSeparator}dl_${song.id}_${DateTime.now().microsecondsSinceEpoch}_$fileName',
      );

      await _downloadDio.download(
        playUrl.url,
        tempFile.path,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          final effectiveTotal = total > 0 ? total : playUrl.fileSize;
          onProgress?.call(
            received,
            effectiveTotal,
            '正在下载音频…',
            actualLabel,
          );
        },
      );

      if (cancelToken?.isCancelled == true) {
        return const _SingleDownloadResult(ok: false);
      }

      if (!await tempFile.exists() || (await tempFile.length()) == 0) {
        final msg = '下载《${song.title}》失败：写入文件为空';
        if (!silentToast) showToast(msg);
        return _SingleDownloadResult(ok: false, errorMessage: msg);
      }

      final downloadedLength = await tempFile.length();
      onProgress?.call(
        downloadedLength,
        downloadedLength,
        '正在写入系统音乐库…',
        actualLabel,
      );

      // 下载期间其他任务可能已提交同名文件，在锁内重新检查并确定最终主名。
      final File source = tempFile;
      final result = await withStemLock(stem, () async {
        if (cancelToken?.isCancelled == true) {
          return const _SingleDownloadResult(ok: false);
        }
        if (skipExisting && await isSongAlreadyDownloaded(song)) {
          return skipped();
        }
        if (cancelToken?.isCancelled == true) {
          return const _SingleDownloadResult(ok: false);
        }
        final (effectiveStem, directory) = await _saveAudio(
          source,
          song,
          stem,
          ext,
        );
        final location = directory?.path ?? 'Music/桃音';
        if (!silentToast) {
          showToast('《${song.title}》[$actualLabel]已保存至 $location');
        }

        if (saveLyric && cancelToken?.isCancelled != true) {
          onProgress?.call(1, 1, '正在保存同名歌词 (.lrc)…', actualLabel);
          await _saveCompanionLyric(song, effectiveStem, directory);
        }
        return _SingleDownloadResult(
          ok: true,
          qualityBadge: actualLabel,
          savedLocation: location,
        );
      });
      if (!result.ok || result.skipped) return result;

      // 可选：同步保存高清封面至相册
      if (saveCover && cancelToken?.isCancelled != true) {
        onProgress?.call(1, 1, '正在保存高清封面…', actualLabel);
        try {
          await SongCoverSaver.saveSongCover(
            (contextForCover != null && contextForCover.mounted)
                ? contextForCover
                : null,
            song,
          );
        } catch (e) {
          debugPrint('[SongDownloadService] 附带保存封面失败: $e');
        }
      }

      // 单曲直接调用且未禁用自动刷新时，后台触发本地曲库刷新
      if (autoRefreshLibrary &&
          contextForCover != null &&
          contextForCover.mounted) {
        try {
          final lib = Provider.of<LibraryProvider>(
            contextForCover,
            listen: false,
          );
          unawaited(
            Future<void>.delayed(const Duration(milliseconds: 600), () async {
              await lib.loadLocalMusic();
            }),
          );
        } catch (_) {}
      }

      return result;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        debugPrint('[SongDownloadService] download cancelled: ${song.title}');
        return const _SingleDownloadResult(ok: false);
      }
      debugPrint('[SongDownloadService] download error: $e');
      final msg = '下载《${song.title}》失败：${e.message ?? e.type.name}';
      if (!silentToast) showToast(msg);
      return _SingleDownloadResult(ok: false, errorMessage: msg);
    } catch (e) {
      debugPrint('[SongDownloadService] download error: $e');
      final msg = '下载《${song.title}》失败：$e';
      if (!silentToast) showToast(msg);
      return _SingleDownloadResult(ok: false, errorMessage: msg);
    } finally {
      _downloadingIds.remove(song.id);
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// 返回音频和歌词共用的主名与目录。目录为空时使用 Android 公共媒体库。
  static Future<(String, Directory?)> _saveAudio(
    File source,
    Song song,
    String stem,
    String ext,
  ) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final effectiveStem = await _resolveAndroidStem(stem, ext);
        await _channel.invokeMethod<String>('saveAudio', {
          'path': source.path,
          'fileName': '$effectiveStem.$ext',
          'title': song.title,
          'artist': song.artist,
          'album': song.album,
        });
        return (effectiveStem, null);
      } catch (e) {
        debugPrint('[SongDownloadService] Android saveAudio error: $e');
      }
    }
    final dir = await _localMusicDirectory();
    final effectiveStem = await resolveUniqueFileStem(dir, stem, ext);
    await saveAudioAtomically(source, dir, '$effectiveStem.$ext');
    return (effectiveStem, dir);
  }

  /// 获取并保存同名 LRC 歌词文件
  static Future<void> _saveCompanionLyric(
    Song song,
    String fileStem,
    Directory? directory,
  ) async {
    try {
      final lyric = await KugouApiClient().getLyric(
        song.id,
        songName: song.artist.isNotEmpty
            ? '${song.artist} - ${song.title}'
            : song.title,
        fmt: 'lrc',
        decode: true,
      );
      final lrcText = (lyric?.decodedContent ?? lyric?.content ?? '').trim();
      if (lrcText.isEmpty) return;

      final lrcFileName = '$fileStem.lrc';
      if (directory == null) {
        await _channel.invokeMethod<String>('saveLyric', {
          'content': lrcText,
          'fileName': lrcFileName,
        });
      } else {
        final lrcFile = File(
          '${directory.path}${Platform.pathSeparator}$lrcFileName',
        );
        await lrcFile.writeAsString(lrcText);
      }
    } catch (e) {
      debugPrint('[SongDownloadService] 附带保存歌词失败: $e');
    }
  }
}

class _DownloadQualityTile extends StatelessWidget {
  final DownloadQualityOption option;
  final bool isSelected;
  final VoidCallback onTap;

  const _DownloadQualityTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Material(
      color: isSelected
          ? colorScheme.secondaryContainer.withValues(alpha: 0.7)
          : colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  option.badge,
                  style: textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      option.title,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      option.subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.download_for_offline_outlined,
                size: 20,
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 实时下载进度对话框
class _DownloadProgressDialog extends StatelessWidget {
  final ValueListenable<DownloadProgressState> progress;
  final VoidCallback onBackground;
  final VoidCallback onCancel;
  final VoidCallback onRetryFailed;
  final VoidCallback onClose;

  const _DownloadProgressDialog({
    required this.progress,
    required this.onBackground,
    required this.onCancel,
    required this.onRetryFailed,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return ValueListenableBuilder<DownloadProgressState>(
      valueListenable: progress,
      builder: (context, state, _) {
        final isBatch = state.totalCount > 1;
        final filePct = state.fileProgress != null
            ? '${(state.fileProgress! * 100).toStringAsFixed(0)}%'
            : '';
        final bytesLabel = state.totalBytes > 0
            ? '${SongDownloadService.formatBytes(state.receivedBytes)} / ${SongDownloadService.formatBytes(state.totalBytes)}'
            : (state.receivedBytes > 0
                  ? SongDownloadService.formatBytes(state.receivedBytes)
                  : '');

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          backgroundColor: colorScheme.surfaceContainerLow,
          elevation: 6,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        state.isCompleted
                            ? (state.failedCount > 0 && state.successCount == 0
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_rounded)
                            : Icons.downloading_rounded,
                        color:
                            state.isCompleted &&
                                state.failedCount > 0 &&
                                state.successCount == 0
                            ? colorScheme.error
                            : colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isBatch
                              ? '批量下载 (${state.currentIndex}/${state.totalCount})'
                              : '下载歌曲',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (state.qualityBadge.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            state.qualityBadge,
                            style: textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    state.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    state.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: state.isCompleted ? 1.0 : state.fileProgress,
                      minHeight: 7,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          state.statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (bytesLabel.isNotEmpty || filePct.isNotEmpty)
                        Text(
                          [bytesLabel, filePct]
                              .where((e) => e.isNotEmpty)
                              .join(' · '),
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  if (isBatch) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: state.batchProgress,
                        minHeight: 5,
                        color: colorScheme.tertiary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '总进度：成功 ${state.successCount} 首'
                      '${state.skippedCount > 0 ? ' · 跳过 ${state.skippedCount} 首' : ''}'
                      '${state.failedCount > 0 ? ' · 失败 ${state.failedCount} 首' : ''} / 共 ${state.totalCount} 首',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!state.isCompleted) ...[
                        TextButton(
                          onPressed: onCancel,
                          child: const Text('取消'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: onBackground,
                          child: const Text('后台下载'),
                        ),
                      ] else ...[
                        if (!state.isCancelled && state.failedSongs.isNotEmpty) ...[
                          FilledButton.tonal(
                            onPressed: onRetryFailed,
                            child: Text('重试失败 (${state.failedSongs.length})'),
                          ),
                          const SizedBox(width: 8),
                        ],
                        FilledButton(
                          onPressed: onClose,
                          child: const Text('完成'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 歌单批量选曲下载对话框
class _BatchSongPickerDialog extends StatefulWidget {
  final List<Song> songs;
  final String? playlistTitle;

  const _BatchSongPickerDialog({
    required this.songs,
    this.playlistTitle,
  });

  @override
  State<_BatchSongPickerDialog> createState() => _BatchSongPickerDialogState();
}

class _BatchSongPickerDialogState extends State<_BatchSongPickerDialog> {
  late final Set<int> _selectedIndices =
      Set<int>.from(List<int>.generate(widget.songs.length, (i) => i));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final allSelected = _selectedIndices.length == widget.songs.length;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      backgroundColor: colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '批量下载歌曲',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (widget.playlistTitle != null &&
                                widget.playlistTitle!.isNotEmpty)
                              widget.playlistTitle!,
                            '已选 ${_selectedIndices.length} / ${widget.songs.length} 首',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (allSelected) {
                          _selectedIndices.clear();
                        } else {
                          _selectedIndices.addAll(
                            List<int>.generate(widget.songs.length, (i) => i),
                          );
                        }
                      });
                    },
                    child: Text(allSelected ? '取消全选' : '全选'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.songs.length,
                itemBuilder: (context, index) {
                  final song = widget.songs[index];
                  final checked = _selectedIndices.contains(index);
                  return CheckboxListTile(
                    dense: true,
                    value: checked,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIndices.add(index);
                        } else {
                          _selectedIndices.remove(index);
                        }
                      });
                    },
                    title: Text(
                      song.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      song.artist.isEmpty ? '未知歌手' : song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _selectedIndices.isEmpty
                        ? null
                        : () {
                            final ordered = _selectedIndices.toList()..sort();
                            Navigator.of(context).pop(
                              [for (final i in ordered) widget.songs[i]],
                            );
                          },
                    child: const Text('下一步：选音质'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
