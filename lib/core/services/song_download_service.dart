import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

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

  const DownloadChoice({
    required this.quality,
    required this.saveLyric,
    required this.saveCover,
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
    this.isCompleted = false,
    this.isCancelled = false,
  });

  double? get fileProgress =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  double get batchProgress =>
      totalCount > 0 ? ((successCount + failedCount) / totalCount).clamp(0.0, 1.0) : 0.0;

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
      isCompleted: isCompleted ?? this.isCompleted,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }
}

/// 歌曲音频下载与保存服务（支持五档音质、实时进度、自动刷新曲库、附带歌词/封面、歌单批量下载）
class SongDownloadService {
  const SongDownloadService._();

  static const MethodChannel _channel =
      MethodChannel('com.md3music.md3music/image_saver');

  /// 正在下载中的歌曲 ID 集合，避免重复点击多次下载
  static final Set<String> _downloadingIds = <String>{};

  /// 记录用户上次选择的下载音质（默认无损音质）
  static String _lastSelectedQuality = KugouQuality.lossless;

  /// 记录用户是否希望下载时同时保存同名 .lrc 歌词（默认开启）
  static bool _lastSaveLyric = true;

  /// 记录用户是否希望下载时同时保存高清封面到相册（默认关闭）
  static bool _lastSaveCover = false;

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

  /// 弹出音质与附带选项（歌词/封面）选择弹窗
  static Future<DownloadChoice?> _pickDownloadChoice(
    BuildContext context, {
    String headerTitle = '选择下载音质',
    required String headerSubtitle,
  }) async {
    bool saveLyric = _lastSaveLyric;
    bool saveCover = _lastSaveCover;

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
      _lastSelectedQuality = result.quality;
      _lastSaveLyric = result.saveLyric;
      _lastSaveCover = result.saveCover;
    }
    return result;
  }

  /// 启动实时进度弹窗并执行单曲或批量下载任务
  static Future<void> _runWithProgressDialog(
    BuildContext context, {
    required List<Song> songs,
    required DownloadChoice choice,
  }) async {
    LibraryProvider? libraryProvider;
    try {
      libraryProvider = Provider.of<LibraryProvider>(context, listen: false);
    } catch (_) {}

    final first = songs.first;
    final progressNotifier = ValueNotifier<DownloadProgressState>(
      DownloadProgressState(
        title: first.displayName,
        artist: first.artist.isEmpty ? '未知歌手' : first.artist,
        statusText: '准备下载…',
        currentIndex: 1,
        totalCount: songs.length,
      ),
    );

    var cancelled = false;
    var dialogOpen = true;
    CancelToken? activeCancelToken;

    void requestCancel() {
      cancelled = true;
      activeCancelToken?.cancel('用户取消下载');
      progressNotifier.value = progressNotifier.value.copyWith(
        isCancelled: true,
        statusText: '正在取消…',
      );
    }

    // 弹出进度窗（不阻塞后台下载协程）
    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _DownloadProgressDialog(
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
      ),
    ).whenComplete(() {
      dialogOpen = false;
    });

    int successCount = 0;
    int failedCount = 0;

    for (var i = 0; i < songs.length; i++) {
      if (cancelled) break;
      final song = songs[i];
      final token = CancelToken();
      activeCancelToken = token;

      progressNotifier.value = progressNotifier.value.copyWith(
        title: song.displayName,
        artist: song.artist.isEmpty ? '未知歌手' : song.artist,
        statusText: '正在获取下载地址…',
        qualityBadge: '',
        receivedBytes: 0,
        totalBytes: 0,
        currentIndex: i + 1,
        totalCount: songs.length,
        successCount: successCount,
        failedCount: failedCount,
      );

      final ok = await downloadSong(
        song,
        preferredQuality: choice.quality,
        saveLyric: choice.saveLyric,
        saveCover: choice.saveCover,
        contextForCover: context.mounted ? context : null,
        cancelToken: token,
        silentToast: songs.length > 1 || dialogOpen,
        autoRefreshLibrary: false,
        onProgress: (received, total, statusText, qualityBadge) {
          if (cancelled) return;
          progressNotifier.value = progressNotifier.value.copyWith(
            receivedBytes: received,
            totalBytes: total,
            statusText: statusText,
            qualityBadge: qualityBadge ?? progressNotifier.value.qualityBadge,
          );
        },
      );

      if (cancelled) break;
      if (ok) {
        successCount++;
      } else {
        failedCount++;
      }
      progressNotifier.value = progressNotifier.value.copyWith(
        successCount: successCount,
        failedCount: failedCount,
      );
    }

    activeCancelToken = null;
    progressNotifier.value = progressNotifier.value.copyWith(
      isCompleted: true,
      isCancelled: cancelled,
      statusText: cancelled
          ? '已取消下载（已完成 $successCount 首）'
          : (songs.length == 1
                ? (successCount == 1 ? '下载完成' : '下载失败')
                : '批量下载完成：成功 $successCount 首，失败 $failedCount 首'),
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
      showToast('已取消下载${successCount > 0 ? '，已保存 $successCount 首' : ''}');
    } else if (songs.length > 1) {
      showToast(
        '批量下载完成：成功 $successCount 首${failedCount > 0 ? '，失败 $failedCount 首' : ''}（Music/天乐）',
        long: true,
      );
    } else if (successCount == 1) {
      final badge = progressNotifier.value.qualityBadge;
      final qPart = badge.isNotEmpty ? '[$badge]' : '';
      showToast(
        defaultTargetPlatform == TargetPlatform.windows
            ? '《${first.title}》$qPart已保存至 Music\\天乐'
            : '《${first.title}》$qPart已保存至系统音乐库 (Music/天乐)',
        long: true,
      );
    }

    // 如果弹窗仍在打开，短暂延迟后自动关闭
    if (dialogOpen && context.mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (dialogOpen && context.mounted) {
        Navigator.of(context, rootNavigator: false).maybePop();
      }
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
      if (!silentToast) showToast('该歌曲已是本地歌曲，无需下载');
      return false;
    }

    if (_downloadingIds.contains(song.id)) {
      if (!silentToast) showToast('《${song.title}》正在下载中，请勿重复操作');
      return false;
    }

    _downloadingIds.add(song.id);
    File? tempFile;

    try {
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

      if (cancelToken?.isCancelled == true) return false;

      if (playUrl == null || playUrl.url.isEmpty) {
        onProgress?.call(0, 0, '获取下载链接失败（可能需要 VIP 或暂无版权）', null);
        if (!silentToast) {
          showToast('获取《${song.title}》下载链接失败，该歌曲可能需要 VIP 或暂无版权');
        }
        return false;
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

      final cleanArtist = sanitizeFileName(song.artist);
      final cleanTitle = sanitizeFileName(song.title);
      final stem = cleanArtist.isNotEmpty
          ? '$cleanArtist - $cleanTitle'
          : cleanTitle;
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

      // 下载到临时文件（带实时进度回调和取消令牌）
      final tempDir = await getTemporaryDirectory();
      tempFile = File(
        '${tempDir.path}${Platform.pathSeparator}dl_${song.id}_$fileName',
      );

      final dio = Dio();
      await dio.download(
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
        options: Options(
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(minutes: 6),
        ),
      );

      if (cancelToken?.isCancelled == true) return false;

      if (!await tempFile.exists() || (await tempFile.length()) == 0) {
        if (!silentToast) showToast('下载《${song.title}》失败：写入文件为空');
        return false;
      }

      onProgress?.call(
        await tempFile.length(),
        await tempFile.length(),
        '正在写入系统音乐库…',
        actualLabel,
      );

      // 保存至目标系统音乐库
      if (defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _channel.invokeMethod<String>('saveAudio', {
            'path': tempFile.path,
            'fileName': fileName,
            'title': song.title,
            'artist': song.artist,
            'album': song.album,
          });
          if (!silentToast) {
            showToast('《${song.title}》[$actualLabel]已保存至系统音乐库 (Music/天乐)');
          }
        } catch (e) {
          debugPrint('[SongDownloadService] Android saveAudio error: $e');
          final extDirs = await getExternalStorageDirectories(
            type: StorageDirectory.music,
          );
          final baseDir = (extDirs != null && extDirs.isNotEmpty)
              ? extDirs.first
              : await getApplicationDocumentsDirectory();
          final dest = File(
            '${baseDir.path}${Platform.pathSeparator}$fileName',
          );
          await tempFile.copy(dest.path);
          if (!silentToast) showToast('《${song.title}》已下载至：${dest.path}');
        }
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        final userProfile = Platform.environment['USERPROFILE'] ?? '';
        final musicDir = Directory('$userProfile\\Music\\天乐');
        if (!await musicDir.exists()) {
          await musicDir.create(recursive: true);
        }
        final dest = File('${musicDir.path}\\$fileName');
        await tempFile.copy(dest.path);
        if (!silentToast) {
          showToast('《${song.title}》[$actualLabel]已下载至：Music\\天乐\\$fileName');
        }
      } else {
        final docDir = await getApplicationDocumentsDirectory();
        final dest = File('${docDir.path}${Platform.pathSeparator}$fileName');
        await tempFile.copy(dest.path);
        if (!silentToast) showToast('《${song.title}》已下载完成');
      }

      // 可选：同步保存同名 LRC 歌词
      if (saveLyric && cancelToken?.isCancelled != true) {
        onProgress?.call(1, 1, '正在保存同名歌词 (.lrc)…', actualLabel);
        await _saveCompanionLyric(song, stem);
      }

      // 可选：同步保存高清封面至相册
      if (saveCover &&
          contextForCover != null &&
          contextForCover.mounted &&
          cancelToken?.isCancelled != true) {
        onProgress?.call(1, 1, '正在保存高清封面…', actualLabel);
        try {
          await SongCoverSaver.saveSongCover(contextForCover, song);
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

      return true;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        debugPrint('[SongDownloadService] download cancelled: ${song.title}');
        return false;
      }
      debugPrint('[SongDownloadService] download error: $e');
      if (!silentToast) showToast('下载《${song.title}》失败：${e.message ?? e}');
      return false;
    } catch (e) {
      debugPrint('[SongDownloadService] download error: $e');
      if (!silentToast) showToast('下载《${song.title}》失败：$e');
      return false;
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

  /// 获取并保存同名 LRC 歌词文件
  static Future<void> _saveCompanionLyric(Song song, String fileStem) async {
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
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _channel.invokeMethod<String>('saveLyric', {
          'content': lrcText,
          'fileName': lrcFileName,
        });
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        final userProfile = Platform.environment['USERPROFILE'] ?? '';
        final musicDir = Directory('$userProfile\\Music\\天乐');
        if (!await musicDir.exists()) {
          await musicDir.create(recursive: true);
        }
        final lrcFile = File('${musicDir.path}\\$lrcFileName');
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

  const _DownloadProgressDialog({
    required this.progress,
    required this.onBackground,
    required this.onCancel,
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
                            ? Icons.check_circle_rounded
                            : Icons.downloading_rounded,
                        color: colorScheme.primary,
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
                      '总进度：成功 ${state.successCount} 首${state.failedCount > 0 ? ' · 失败 ${state.failedCount} 首' : ''} / 共 ${state.totalCount} 首',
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
                      ] else
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('完成'),
                        ),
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
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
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
                        if (widget.playlistTitle != null &&
                            widget.playlistTitle!.isNotEmpty)
                          Text(
                            widget.playlistTitle!,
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '已选 ${_selectedIndices.length} / ${widget.songs.length} 首',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Row(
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
                                final ordered = _selectedIndices.toList()
                                  ..sort();
                                Navigator.of(context).pop(
                                  [for (final i in ordered) widget.songs[i]],
                                );
                              },
                        child: const Text('下一步：选音质'),
                      ),
                    ],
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
