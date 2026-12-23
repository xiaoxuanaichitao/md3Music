import 'package:dpad/dpad.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/build_flags.dart';
import '../core/layout/adaptive_navigator.dart';
import '../core/services/audio_micro_cache_service.dart';
import '../data/models/song.dart';
import '../modules/discover/discover_page.dart' show DailyRecommendDetailPage;
import '../modules/settings/cached_audio_page.dart';
import '../modules/user/listen_stats_page.dart';
import '../providers/kugou_provider.dart';
import '../providers/player_provider.dart';
import '../services/kugou_api/kugou_models.dart';
import 'smart_artwork_image.dart';
import 'studio_motion/studio_motion.dart';
import 'studio_motion/studio_stage.dart';

class TaoToneDiscoverBentoStrip extends StatelessWidget {
  const TaoToneDiscoverBentoStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final songs = context.select<KugouProvider?, List<KugouSongDetail>>(
      (p) => p?.recommendSongs ?? const [],
    );
    final cache = AudioMicroCacheService.instance;
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 132,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 13,
            child: _tile(
              context,
              () {
                final player = context.read<PlayerProvider?>();
                if (songs.isNotEmpty && player != null) {
                  player.playOnlinePlaylist(songs.map((s) => s.toSong()).toList(), 0);
                } else {
                  AdaptiveNav.openDetail(context, (_) => const DailyRecommendDetailPage());
                }
              },
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _covers([for (final s in songs.take(3)) s.toSong()]),
                          ),
                        )),
                        const CircleAvatar(
                          radius: 17,
                          backgroundColor: studioPeach,
                          child: Icon(Icons.play_arrow_rounded, color: Color(0xFF2E1618)),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Flexible(
                      flex: 5,
                      child: _copy(context, '每日漫游',
                          songs.isEmpty ? '专属歌单正在就位' : '今日精选 ${songs.length} 首',
                          large: true),
                    ),
                  ],
                ),
              ),
              color: Color.alphaBlend(studioPeach.withValues(alpha: .18), cs.surfaceContainerLow),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _tile(
                  context,
                  () => AdaptiveNav.openDetail(context, (_) =>
                      const ListenStatsPage(initialSource: ListenStatsSource.local)),
                  _shortcut(context, Icons.insights_rounded, '听歌档案', '节律与画像'),
                )),
                const SizedBox(height: 8),
                Expanded(child: _tile(
                  context,
                  () => AdaptiveNav.openDetail(context, (_) => const CachedAudioPage()),
                  ListenableBuilder(
                    listenable: cache,
                    builder: (context, _) {
                      final mb = (cache.cachedBytes / (1024 * 1024)).toStringAsFixed(1);
                      return _shortcut(context, Icons.offline_pin_outlined, '离线微缓存',
                          cache.cachedSongCount == 0
                              ? (cache.enabled ? '边听边存已开启' : '边听边存已关闭')
                              : '已缓存 ${cache.cachedSongCount} 首 · $mb MB');
                    },
                  ),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, VoidCallback tap, Widget child, {Color? color}) {
    final tile = StudioSpotlightCard(
      color: color ?? Theme.of(context).colorScheme.surfaceContainerLowest,
      child: StudioClickSpark(
        child: Material(
          color: Colors.transparent,
          child: InkWell(onTap: tap, child: child),
        ),
      ),
    );
    return kTvBuild
        ? DpadFocusable(onSelect: tap, child: ExcludeFocus(child: tile))
        : tile;
  }

  Widget _covers(List<Song> songs) => SizedBox(
    width: 86,
    height: 48,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = (songs.isEmpty ? 3 : songs.length) - 1; i >= 0; i--)
          Positioned(
            left: i * 21.0,
            top: i == 1 ? 0 : 3,
            child: Transform.rotate(
              angle: (i - 1) * .14,
              child: Container(
                width: 43,
                height: 43,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: const [Color(0xFF34232A), Color(0xFFAD6155), studioPeach][i],
                  border: Border.all(color: Colors.white54),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5)],
                ),
                child: songs.isEmpty
                    ? const Icon(Icons.album_rounded, color: studioPeach)
                    : SmartArtworkImage(
                        artworkUri: songs[i].artworkUri,
                        fallbackFilePath: songs[i].localPath,
                        songId: songs[i].id,
                        size: 41,
                        borderRadius: 10,
                      ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _shortcut(BuildContext context, IconData icon, String title, String note) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: studioPeach.withValues(alpha: .25),
            child: Icon(icon, size: 18, color: dark ? studioPeach : const Color(0xFFA44932)),
          ),
          const SizedBox(width: 6),
          Expanded(child: _copy(context, title, note)),
        ],
      ),
    );
  }

  Widget _copy(BuildContext context, String title, String note, {bool large = false}) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: TextStyle(
            fontSize: large ? 18 : 14, fontWeight: FontWeight.w800, color: cs.onSurface,
          )),
        )),
        const SizedBox(height: 3),
        Flexible(child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(note, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
        )),
      ],
    );
  }
}
