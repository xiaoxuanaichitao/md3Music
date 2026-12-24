import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/local_lyric_loader.dart';
import '../../data/models/song.dart';
import '../../data/repositories/song_match_repository.dart';
import '../../providers/kugou_provider.dart';
import '../../providers/song_match_provider.dart';
import '../../services/kugou_api/kugou_models.dart';

/// AM 与 YesPlay 共用取词顺序。正文首包和补全的翻译、罗马音走同一个回调。
Future<void> loadPlayerLyrics(
  BuildContext context,
  Song song, {
  required bool Function() isCurrent,
  required void Function(String text, {String? translationText, String? romaText})
      onLyrics,
}) async {
  await SongMatchRepository().ensureLoaded();
  if (!isCurrent()) return;
  final match = matchInfoForSong(song);
  if (!song.isOnline && !song.isCloud && match?.preferOnlineLyrics != true) {
    var path = song.localPath;
    if (path != null && path.isNotEmpty) {
      if (path.startsWith('file://')) path = Uri.parse(path).toFilePath();
      final embedded = await LocalLyricLoader.loadForAudioAsync(path);
      if (!isCurrent()) return;
      if (embedded != null && embedded.isNotEmpty) {
        onLyrics(embedded);
        return;
      }
    }
  }

  void publish(KugouLyric? lyric) {
    if (!isCurrent()) return;
    // displayLyric 本身按 KRC、LRC、原始内容的优先级回退。
    onLyrics(
      lyric?.displayLyric ?? '',
      translationText: lyric?.translatedContent,
      romaText: lyric?.romaContent,
    );
  }

  if (!context.mounted) return;
  final matchedHash = match != null && match.isMatched ? match.hash : null;
  final result = await context.read<KugouProvider>().getLyric(
    matchedHash ?? (song.isOnline ? song.id : ''),
    songName: song.artist == '未知艺术家'
        ? song.title
        : '${song.title} ${song.artist}',
    onProgress: publish,
  );
  publish(result);
}
