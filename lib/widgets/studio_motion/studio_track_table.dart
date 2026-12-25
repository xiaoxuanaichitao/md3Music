import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../data/models/song.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/local_favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../smart_artwork_image.dart';
import '../song_list_item.dart';
import 'studio_glass.dart';

class StudioTrackTable extends StatelessWidget {
  const StudioTrackTable({
    super.key,
    required this.poster,
    required this.songs,
    required this.controller,
    required this.search,
    required this.onSearch,
    required this.sort,
    required this.onPlay,
    this.onLongPress,
    this.onMore,
    this.banner,
    this.loading = false,
  });
  static const rowHeight = 64.0;
  static void reveal(ScrollController controller, int index) {
    if (!controller.hasClients) return;
    final position = controller.position;
    controller.animateTo(
      ((index + .5) * rowHeight - position.viewportDimension / 2).clamp(
        0.0,
        position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  final Widget poster, sort;
  final Widget? banner;
  final List<Song> songs;
  final ScrollController controller;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final ValueChanged<int> onPlay;
  final ValueChanged<int>? onLongPress;
  final ValueChanged<Song>? onMore;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = context.select<PlayerProvider?, String?>(
      (p) => p?.currentSong?.id,
    );
    Widget line(String value, {bool bold = false, Color? color}) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: bold ? 14 : 12,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        color: color ?? (bold ? cs.onSurface : cs.onSurfaceVariant),
      ),
    );
    Widget columns(
      Widget number,
      Widget title,
      String album,
      String time,
      Widget trailing,
    ) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          SizedBox(width: 40, child: Center(child: number)),
          Expanded(flex: 3, child: title),
          const SizedBox(width: 12),
          Expanded(flex: 2, child: line(album)),
          SizedBox(
            width: 58,
            child: Align(
              alignment: Alignment.centerRight,
              child: line(time),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(width: 80, child: trailing),
        ],
      ),
    );

    Widget track(int i) {
      final song = songs[i];
      final active = song.id == current;
      return Material(
        color: active ? cs.primary.withValues(alpha: .10) : Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusColor: Colors.transparent,
          onTap: () => onPlay(i),
          onLongPress: onLongPress == null ? null : () => onLongPress!(i),
          child: columns(
            active
                ? Icon(Icons.equalizer_rounded, color: cs.primary, size: 19)
                : line('${i + 1}'),
            Row(
              children: [
                SmartArtworkImage(
                  size: 42,
                  borderRadius: 10,
                  songId: song.id,
                  artworkUri: song.artworkUri,
                  fallbackFilePath: song.localPath,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: line(
                          song.displayName,
                          bold: true,
                          color: active ? cs.primary : null,
                        ),
                      ),
                      Flexible(child: line(song.artist)),
                    ],
                  ),
                ),
              ],
            ),
            song.album,
            song.displayDuration,
            _TrackRowActions(
              song: song,
              onMore: onMore ??
                  (s) => SongListItem.showSongMoreMenu(context, s),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: StudioGlassPalette.of(context).canvasBase,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: '返回',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: search,
                        onChanged: onSearch,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: cs.onSurface.withValues(alpha: .06),
                          hintText: '搜索歌曲或歌手',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    search.clear();
                                    onSearch('');
                                  },
                                ),
                          border: OutlineInputBorder(
                            borderSide: BorderSide.none,
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    sort,
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width >= 1100
                          ? 320
                          : 300,
                      child: SingleChildScrollView(
                        primary: false,
                        padding: const EdgeInsets.only(bottom: 16),
                        child: poster,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        children: [
                          if (banner != null)
                            Flexible(
                              fit: FlexFit.loose,
                              flex: 1,
                              child: SingleChildScrollView(child: banner),
                            ),
                          SizedBox(
                            height: 40,
                            child: columns(
                              line('#'),
                              line('标题'),
                              '专辑',
                              '时长',
                              const SizedBox.shrink(),
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: loading
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : songs.isEmpty
                                ? Center(
                                    child: line(
                                      search.text.isEmpty
                                          ? '暂无歌曲'
                                          : '没有找到相关歌曲',
                                    ),
                                  )
                                : ListView.builder(
                                    controller: controller,
                                    itemCount: songs.length,
                                    itemExtent: rowHeight,
                                    itemBuilder: (_, i) => track(i),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackRowActions extends StatelessWidget {
  const _TrackRowActions({required this.song, required this.onMore});

  final Song song;
  final ValueChanged<Song> onMore;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final onlineFav = context.select<FavoritesProvider?, bool>(
      (f) => f?.isFavorite(song.id) ?? false,
    );
    final localFav = context.select<LocalFavoritesProvider?, bool>(
      (f) => f?.isFavorite(song.id) ?? false,
    );
    final liked = song.isOnline ? onlineFav : localFav;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          tooltip: liked ? '取消收藏' : '收藏',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          onPressed: () {
            if (song.isOnline) {
              context.read<FavoritesProvider?>()?.toggleFavorite(song);
            } else {
              context.read<LocalFavoritesProvider?>()?.toggleFavorite(song.id);
            }
          },
          icon: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 19,
            color: liked ? Colors.redAccent : cs.onSurfaceVariant,
          ),
        ),
        IconButton(
          tooltip: '更多',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          onPressed: () => onMore(song),
          icon: Icon(
            Icons.more_vert_rounded,
            size: 19,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
