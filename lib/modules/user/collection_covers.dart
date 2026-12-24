import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/services/audio_micro_cache_service.dart';
import '../../data/models/song.dart';
import '../../data/repositories/collection_cover_store.dart';
import '../../data/repositories/favorite_lists_cache.dart';
import '../../data/repositories/history_repository.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import '../../services/kugou_api/kugou_models.dart';
import '../../widgets/studio_motion/studio_motion.dart';

class CollectionCovers {
  CollectionCovers(this.sources, this.candidates);
  final Map<StudioOrganicCoverKind, CollectionCoverCandidate?> sources;
  final List<CollectionCoverCandidate> candidates;
  Widget tile(StudioOrganicCoverKind kind) {
    final c = sources[kind];
    return StudioCollectionCoverTile(
      kind: kind,
      autoArtworkUri: c?.artworkUri,
      autoSongId: c?.songId,
      autoFallbackPath: c?.fallbackFilePath,
    );
  }

  void pick(BuildContext context, StudioOrganicCoverKind kind, String title) {
    showCollectionCoverPicker(
      context,
      collectionKey: kind.name,
      title: title,
      candidates: candidates,
    );
  }
}

class CollectionCoversBuilder extends StatelessWidget {
  const CollectionCoversBuilder({
    super.key,
    this.playlists,
    this.likedCover,
    required this.builder,
  });
  final List<KugouPlaylistBrief>? playlists;
  final String? likedCover;
  final Widget Function(BuildContext, CollectionCovers) builder;

  @override
  Widget build(BuildContext context) {
    final current = context.select<PlayerProvider?, Song?>(
      (p) => p?.currentSong,
    );
    final local = context.select<LibraryProvider?, Song?>(
      (p) => p?.songs.firstOrNull,
    );
    final favorites = context.watch<FavoritesProvider?>();
    final cache = AudioMicroCacheService.instance;
    return _StoredCovers(
      key: ValueKey((KugouApiClient().userid, current?.id)),
      loadPlaylists: playlists == null,
      builder: (history, saved) => ListenableBuilder(
        listenable: cache,
        builder: (context, _) {
          CollectionCoverCandidate song(Song s) => CollectionCoverCandidate(
            label: s.title,
            artworkUri: s.artworkUri,
            songId: s.id,
            fallbackFilePath: s.localPath,
          );
          final lists = [
            for (final p in playlists ?? saved)
              if (p.coverUrl?.trim().isNotEmpty == true)
                CollectionCoverCandidate(label: p.name, artworkUri: p.coverUrl),
          ];
          final recent = history.map(song).toList();
          final cached = [
            for (final e in cache.cachedEntries)
              CollectionCoverCandidate(
                label: e.displayTitle,
                artworkUri: e.artworkUri,
                songId: e.hash,
                fallbackFilePath: e.filePath,
              ),
          ];
          final now = current == null ? null : song(current);
          final firstFavorite =
              favorites?.favorites.firstOrNull ??
              favorites?.cloudFavoriteSongs.firstOrNull;
          final liked =
              lists.where((c) => c.label == '我喜欢').firstOrNull ??
              (likedCover?.isNotEmpty == true
                  ? CollectionCoverCandidate(
                      label: '我喜欢',
                      artworkUri: likedCover,
                    )
                  : firstFavorite == null
                  ? null
                  : song(firstFavorite));
          final localArt = local == null ? null : song(local);
          final cloud = [...recent, ...lists]
              .where(
                (c) =>
                    c.artworkUri?.trim().isNotEmpty == true ||
                    c.fallbackFilePath?.isNotEmpty == true,
              )
              .firstOrNull;
          return builder(
            context,
            CollectionCovers(
              {
                StudioOrganicCoverKind.liked: liked,
                StudioOrganicCoverKind.cached:
                    cached
                        .where((c) => c.artworkUri?.trim().isNotEmpty == true)
                        .firstOrNull ??
                    cached.firstOrNull,
                StudioOrganicCoverKind.recent: recent.firstOrNull,
                StudioOrganicCoverKind.local: localArt,
                StudioOrganicCoverKind.archive:
                    now ?? recent.firstOrNull ?? liked,
                StudioOrganicCoverKind.cloud: cloud ?? recent.firstOrNull,
              },
              [...lists, ?liked, ?now, ...recent, ...cached, ?localArt],
            ),
          );
        },
      ),
    );
  }
}

class _StoredCovers extends StatefulWidget {
  const _StoredCovers({
    super.key,
    required this.loadPlaylists,
    required this.builder,
  });
  final bool loadPlaylists;
  final Widget Function(List<Song>, List<KugouPlaylistBrief>) builder;
  @override
  State<_StoredCovers> createState() => _StoredCoversState();
}

class _StoredCoversState extends State<_StoredCovers> {
  List<Song> history = [];
  List<KugouPlaylistBrief> lists = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await CollectionCoverStore.loadAll();
    final songs = await HistoryRepository().getHistory();
    final saved = widget.loadPlaylists
        ? await FavoriteListsCache.readPlaylists()
        : <KugouPlaylistBrief>[];
    if (!mounted) return;
    setState(() {
      history = songs;
      lists = saved;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(history, lists);
}
