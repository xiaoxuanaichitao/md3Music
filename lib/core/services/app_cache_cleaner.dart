import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// 清理应用临时目录结果。
class TempCacheCleanResult {
  const TempCacheCleanResult({
    required this.deletedCount,
    required this.failedCount,
  });

  final int deletedCount;
  final int failedCount;

  bool get hasFailures => failedCount > 0;
}

/// 仅属于本应用写入到临时目录的前缀白名单。
///
/// 在 Windows/Linux/macOS 桌面端，`path_provider.getTemporaryDirectory()` 返回的是
/// 操作系统共享临时目录（例如 `%TEMP%`）。绝不能遍历删除根目录中的任意子项，
/// 否则会误删其他软件正在使用的临时文件。
const List<String> _appOwnedTempDirPrefixes = <String>[
  'md3music-update-',
  'diagnostic_report_',
];

const List<String> _appOwnedTempFilePrefixes = <String>[
  'depth_src_',
  'diagnostic_report_',
  'dl_',
  'recording_',
  'cover_upload_',
];

String _normalizePath(String raw) {
  final normalized = raw.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

String _basename(String raw) {
  final trimmed = raw.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
  final idx = trimmed.lastIndexOf('/');
  return idx < 0 ? trimmed : trimmed.substring(idx + 1);
}

/// 判断给定临时目录是否属于共享系统临时目录（不允许整目录清空）。
bool isSharedSystemTempDirectory(Directory dir, {Directory? systemTemp}) {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    return true;
  }
  final sysTemp = systemTemp ?? Directory.systemTemp;
  return _normalizePath(dir.absolute.path) ==
      _normalizePath(sysTemp.absolute.path);
}

bool _isAppOwnedTempEntity(FileSystemEntity entity) {
  final name = _basename(entity.path);
  if (entity is Directory) {
    if (name == DefaultCacheManager.key) return true;
    return _appOwnedTempDirPrefixes.any(name.startsWith);
  }
  return _appOwnedTempFilePrefixes.any(name.startsWith);
}

/// 安全清理临时目录：
/// - 共享系统临时目录（Windows / 桌面端）：仅删除白名单内明确属于本应用的目录/文件；
/// - 沙盒应用临时目录（Android / iOS）：清理应用自身临时目录中的全部子项。
///
/// 不会静默吞掉失败统计，返回实际删除数与失败数供上层展示真实反馈。
TempCacheCleanResult clearScopedTempDirectory(
  Directory dir, {
  bool? isSharedTempRoot,
}) {
  if (!dir.existsSync()) {
    return const TempCacheCleanResult(deletedCount: 0, failedCount: 0);
  }

  final shared = isSharedTempRoot ?? isSharedSystemTempDirectory(dir);
  int deleted = 0;
  int failed = 0;

  final List<FileSystemEntity> entities;
  try {
    entities = dir.listSync(followLinks: false);
  } catch (_) {
    return const TempCacheCleanResult(deletedCount: 0, failedCount: 1);
  }

  for (final entity in entities) {
    if (shared && !_isAppOwnedTempEntity(entity)) {
      continue;
    }
    try {
      if (entity is Directory) {
        entity.deleteSync(recursive: true);
      } else {
        entity.deleteSync();
      }
      deleted++;
    } catch (_) {
      failed++;
    }
  }

  return TempCacheCleanResult(deletedCount: deleted, failedCount: failed);
}
