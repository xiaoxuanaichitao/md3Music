import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/core/services/song_download_service.dart';
import 'package:md3music/data/models/song.dart';

void main() {
  group('SongDownloadService', () {
    test('sanitizeFileName removes illegal filesystem characters', () {
      expect(
        SongDownloadService.sanitizeFileName('Artist / Title: *?<>|"'),
        'Artist _ Title_ _____',
      );
      expect(
        SongDownloadService.sanitizeFileName('  周杰伦  -  晴天  '),
        '周杰伦 - 晴天',
      );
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
  });
}
