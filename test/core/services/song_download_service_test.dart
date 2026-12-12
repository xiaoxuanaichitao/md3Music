import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/core/services/song_download_service.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/services/kugou_api/kugou_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SongDownloadService', () {
    setUp(() {
      SongDownloadService.resetPreferencesForTest();
      SharedPreferences.setMockInitialValues({});
    });

    test('sanitizeFileName removes illegal filesystem characters', () {
      expect(
        SongDownloadService.sanitizeFileName('Artist / Title: *?<>|"'),
        'Artist _ Title_ ______',
      );
      expect(
        SongDownloadService.sanitizeFileName('  周杰伦  -  晴天  '),
        '周杰伦 - 晴天',
      );
    });

    test('buildFileStem formats artist and title cleanly', () {
      final withArtist = Song(
        id: '1',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        duration: Duration.zero,
      );
      final noArtist = Song(
        id: '2',
        title: '纯音乐 / Live',
        artist: '',
        album: '',
        duration: Duration.zero,
      );
      expect(SongDownloadService.buildFileStem(withArtist), '周杰伦 - 晴天');
      expect(SongDownloadService.buildFileStem(noArtist), '纯音乐 _ Live');
    });

    group('local audio files', () {
      late Directory dir;

      File file(String name) =>
          File('${dir.path}${Platform.pathSeparator}$name');

      setUp(() async {
        dir = await Directory.systemTemp.createTemp('song_download_');
      });

      tearDown(() async {
        await dir.delete(recursive: true);
      });

      test('resolveUniqueFileStem selects the first free version', () async {
        Future<String> resolve() =>
            SongDownloadService.resolveUniqueFileStem(dir, '晴天', 'flac');

        expect(await resolve(), '晴天');
        expect(await dir.list().isEmpty, isTrue);
        await file('晴天.flac').create();
        expect(await resolve(), '晴天 (2)');
        await file('晴天 (2).flac').create();
        expect(await resolve(), '晴天 (3)');
      });

      test('other audio formats and lyrics reserve their stems', () async {
        await file('晴天.mp3').create();
        await file('晴天 (2).lrc').create();
        expect(
          await SongDownloadService.resolveUniqueFileStem(dir, '晴天', 'flac'),
          '晴天 (3)',
        );
      });

      test('atomic save cleans up after a failed rename', () async {
        final source = await file('source').writeAsBytes([1, 2, 3]);
        await SongDownloadService.saveAudioAtomically(source, dir, 'song.mp3');
        expect(await file('song.mp3').readAsBytes(), [1, 2, 3]);

        // 同名目录使最后一步重命名失败，已复制的临时文件应被清理。
        await Directory(file('blocked.mp3').path).create();
        await expectLater(
          SongDownloadService.saveAudioAtomically(source, dir, 'blocked.mp3'),
          throwsA(isA<FileSystemException>()),
        );
        expect(
          await dir.list().where((file) => file.path.contains('.tmp-')).isEmpty,
          isTrue,
        );
      });
    });

    test('withStemLock serializes case variants but not other stems', () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final order = <String>[];
      final first = SongDownloadService.withStemLock('Song', () async {
        started.complete();
        await release.future;
        order.add('first');
      });
      await started.future;
      final second = SongDownloadService.withStemLock('SONG', () async {
        order.add('second');
      });
      await SongDownloadService.withStemLock('other', () async {
        order.add('other');
      });
      expect(order, ['other']);
      release.complete();
      await Future.wait([first, second]);
      expect(order, ['other', 'first', 'second']);
    });

    test('withStemLock releases queued work after a failure', () async {
      final first = SongDownloadService.withStemLock<void>('song', () async {
        throw StateError('failed save');
      });
      final second = SongDownloadService.withStemLock('song', () async => 42);
      await expectLater(first, throwsStateError);
      expect(await second, 42);
    });

    test('formatBytes formats byte sizes cleanly', () {
      expect(SongDownloadService.formatBytes(0), '0 B');
      expect(SongDownloadService.formatBytes(512), '512 B');
      expect(SongDownloadService.formatBytes(1536), '1.5 KB');
      expect(SongDownloadService.formatBytes(5 * 1024 * 1024), '5.0 MB');
    });

    test('qualityOptions exposes all 5 selectable audio tiers', () {
      expect(SongDownloadService.qualityOptions.length, 5);
      expect(
        SongDownloadService.qualityOptions.map((o) => o.quality).toList(),
        ['viper_tape', 'high', 'flac', '320', '128'],
      );
    });

    test('isDownloadable filters pure local songs', () {
      final online = Song(
        id: 'abc',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        duration: Duration.zero,
        isOnline: true,
      );
      final local = Song(
        id: 'local_1',
        title: '本地歌曲',
        artist: '歌手',
        album: '',
        duration: Duration.zero,
        isOnline: false,
        localPath: '/storage/emulated/0/Music/test.mp3',
      );
      expect(SongDownloadService.isDownloadable(online), isTrue);
      expect(SongDownloadService.isDownloadable(local), isFalse);
    });

    test('savePreferences and loadPreferences persist download choices', () async {
      await SongDownloadService.savePreferences(
        const DownloadChoice(
          quality: KugouQuality.hires,
          saveLyric: false,
          saveCover: true,
          skipExisting: false,
        ),
      );
      SongDownloadService.resetPreferencesForTest();
      expect(SongDownloadService.lastSelectedQuality, KugouQuality.lossless);

      await SongDownloadService.loadPreferences();
      expect(SongDownloadService.lastSelectedQuality, KugouQuality.hires);
      expect(SongDownloadService.lastSaveLyric, isFalse);
      expect(SongDownloadService.lastSaveCover, isTrue);
      expect(SongDownloadService.lastSkipExisting, isFalse);
    });

    test('DownloadProgressState computes progress including skipped songs', () {
      final failedSong = Song(
        id: 'fail_1',
        title: '夜曲',
        artist: '周杰伦',
        album: '',
        duration: Duration.zero,
      );
      final state = const DownloadProgressState(
        title: '夜曲',
        artist: '周杰伦',
        statusText: '下载中',
        receivedBytes: 500,
        totalBytes: 1000,
        totalCount: 4,
        successCount: 1,
        skippedCount: 1,
        failedCount: 1,
      ).copyWith(failedSongs: [failedSong]);

      expect(state.fileProgress, 0.5);
      expect(state.batchProgress, 0.75);
      expect(state.failedSongs, hasLength(1));
      expect(state.failedSongs.single.id, 'fail_1');
    });

    test('isSongAlreadyDownloaded queries native audioExists on Android', () async {
      const channel = MethodChannel('com.md3music.md3music/image_saver');
      String? queriedStem;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'audioExists') {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          queriedStem = args['stem'] as String?;
          return true;
        }
        return null;
      });

      try {
        final song = Song(
          id: 's1',
          title: '七里香',
          artist: '周杰伦',
          album: '七里香',
          duration: Duration.zero,
        );
        final exists = await SongDownloadService.isSongAlreadyDownloaded(song);
        expect(exists, isTrue);
        expect(queriedStem, '周杰伦 - 七里香');
      } finally {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      }
    });
  });
}
