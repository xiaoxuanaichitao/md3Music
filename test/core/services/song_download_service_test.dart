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
