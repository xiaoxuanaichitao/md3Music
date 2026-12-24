import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../data/models/song.dart';
import '../../providers/player_provider.dart';
import '../smart_artwork_image.dart';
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
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = context.select<PlayerProvider?, String?>(
      (p) => p?.currentSong?.id,
    );
    Widget line(String value, {bool bold = false}) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: bold ? 14 : 12,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        color: bold ? cs.onSurface : cs.onSurfaceVariant,
      ),
    );
    Widget columns(Widget number, Widget title, String album, String time) =>
        Padding(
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
                      Flexible(child: line(song.title, bold: true)),
                      Flexible(child: line(song.artist)),
                    ],
                  ),
                ),
              ],
            ),
            song.album,
            song.displayDuration,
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
                            child: columns(line('#'), line('标题'), '专辑', '时长'),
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
                                      search.text.isEmpty ? '暂无歌曲' : '没有找到相关歌曲',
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
