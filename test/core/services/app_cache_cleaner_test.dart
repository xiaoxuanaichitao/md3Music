import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/core/services/app_cache_cleaner.dart';

String _join(String a, String b) => '$a${Platform.pathSeparator}$b';

void main() {
  group('clearScopedTempDirectory', () {
    late Directory sandboxRoot;

    setUp(() {
      sandboxRoot = Directory.systemTemp.createTempSync('md3_cache_clean_test_');
    });

    tearDown(() {
      if (sandboxRoot.existsSync()) {
        sandboxRoot.deleteSync(recursive: true);
      }
    });

    test('共享系统临时目录模式下仅清理本应用自有条目，保留同级无关文件与目录', () {
      // 无关第三方软件临时文件/目录（必须完整保留）
      final otherFile = File(_join(sandboxRoot.path, 'other_app_lock.tmp'))
        ..writeAsStringSync('keep-me');
      final otherDir = Directory(_join(sandboxRoot.path, 'chrome_temp_dir'))
        ..createSync();
      final otherNested = File(_join(otherDir.path, 'session.dat'))
        ..writeAsStringSync('keep-nested');

      // 本应用自有临时目录与文件（必须被清理）
      final imageCacheDir = Directory(
        _join(sandboxRoot.path, DefaultCacheManager.key),
      )..createSync();
      File(_join(imageCacheDir.path, 'img.bin')).writeAsStringSync('img');

      final updateDir = Directory(
        _join(sandboxRoot.path, 'md3music-update-8.2.1'),
      )..createSync();
      File(_join(updateDir.path, 'pkg.zip')).writeAsStringSync('zip');

      final diagDir = Directory(
        _join(sandboxRoot.path, 'diagnostic_report_20261229_090000'),
      )..createSync();
      File(_join(diagDir.path, 'app.log')).writeAsStringSync('log');

      final depthFile = File(_join(sandboxRoot.path, 'depth_src_abc.img'))
        ..writeAsStringSync('depth');
      final dlFile = File(_join(sandboxRoot.path, 'dl_123_1_song.mp3'))
        ..writeAsStringSync('dl');
      final recFile = File(_join(sandboxRoot.path, 'recording_12345.wav'))
        ..writeAsStringSync('wav');
      final coverFile = File(_join(sandboxRoot.path, 'cover_upload_123.png'))
        ..writeAsStringSync('png');

      final result = clearScopedTempDirectory(
        sandboxRoot,
        isSharedTempRoot: true,
      );

      expect(result.hasFailures, isFalse);
      expect(result.deletedCount, 7);

      // 本应用自有缓存均已删除
      expect(imageCacheDir.existsSync(), isFalse);
      expect(updateDir.existsSync(), isFalse);
      expect(diagDir.existsSync(), isFalse);
      expect(depthFile.existsSync(), isFalse);
      expect(dlFile.existsSync(), isFalse);
      expect(recFile.existsSync(), isFalse);
      expect(coverFile.existsSync(), isFalse);

      // 同级无关文件与子目录完好无损
      expect(otherFile.existsSync(), isTrue);
      expect(otherFile.readAsStringSync(), 'keep-me');
      expect(otherDir.existsSync(), isTrue);
      expect(otherNested.existsSync(), isTrue);
      expect(otherNested.readAsStringSync(), 'keep-nested');
    });

    test('沙盒私有临时目录模式下清理目录内全部条目', () {
      final f1 = File(_join(sandboxRoot.path, 'a.tmp'))
        ..writeAsStringSync('1');
      final d1 = Directory(_join(sandboxRoot.path, 'sub'))..createSync();
      File(_join(d1.path, 'b.tmp')).writeAsStringSync('2');

      final result = clearScopedTempDirectory(
        sandboxRoot,
        isSharedTempRoot: false,
      );

      expect(result.hasFailures, isFalse);
      expect(result.deletedCount, 2);
      expect(f1.existsSync(), isFalse);
      expect(d1.existsSync(), isFalse);
    });
  });
}
