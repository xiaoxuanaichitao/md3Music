import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/db/listen_stats_db.dart';
import '../../data/models/song.dart';
import '../../data/repositories/history_repository.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../services/kugou_api/kugou_api_client.dart';
import 'audio_micro_cache_service.dart';

class SmartAudioCacheCoordinator {
  SmartAudioCacheCoordinator(this._favorites, this._player) {
    _favorites.addListener(_sync);
    _sync();
    _startup = Timer(const Duration(seconds: 8), () {
      _lifecycle = AppLifecycleListener(onResume: _run);
      unawaited(_run());
    });
  }

  final FavoritesProvider _favorites;
  final PlayerProvider _player;
  final _cache = AudioMicroCacheService.instance;
  final _stats = ListenStatsDb();
  late final Timer _startup;
  AppLifecycleListener? _lifecycle;
  DateTime? _lastRun;
  bool _disposed = false;

  Set<String> get _ids => {
    ..._favorites.favoriteIds,
    for (final song in _favorites.favorites) song.id,
    for (final song in _favorites.cloudFavoriteSongs) song.id,
  };

  void _sync() {
    // Keep persisted favorite flags until the initial list is available.
    if (_favorites.isLoading && _favorites.favoriteIds.isEmpty) return;
    _cache.syncFavoriteSongIds(_ids);
  }

  Future<void> _run() async {
    try {
      final api = KugouApiClient();
      await _cache.init();
      final user = api.userid;
      bool active() => !_disposed && api.isLoggedIn && api.userid == user &&
          _cache.enabled && _cache.smartFavoriteCacheEnabled;
      if (!active()) return;
      final now = DateTime.now();
      final last = _lastRun;
      if (last != null && now.difference(last) < const Duration(minutes: 30)) {
        return;
      }
      _lastRun = now;
      final counts = await _stats.topPlayedSongCounts(limit: 40)
          .catchError((_) => <String, int>{});
      final history = await HistoryRepository().getHistory()
          .catchError((_) => <Song>[]);
      if (!active()) return;
      final ids = _ids;
      final songs = <String, Song>{};
      for (final song in [
        ..._favorites.favorites,
        ..._favorites.cloudFavoriteSongs,
        ...history,
      ]) {
        if (!song.isOnline || song.id.isEmpty) continue;
        if (ids.contains(song.id) || (counts[song.id] ?? 0) > 1) {
          songs.putIfAbsent(song.id, () => song);
        }
      }
      int tier(String id) => (counts[id] ?? 0) > 1
          ? (ids.contains(id) ? 2 : 1)
          : 0;
      final order = songs.keys.toList();
      final positions = order.asMap().map((i, id) => MapEntry(id, i));
      order.sort((a, b) {
        final priority = tier(b).compareTo(tier(a));
        if (priority != 0) return priority;
        final plays = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
        return plays != 0 ? plays : positions[a]!.compareTo(positions[b]!);
      });
      await _cache.runSmartFavoriteCache(
        candidates: [for (final id in order.take(40)) songs[id]!],
        quality: _player.audioQuality.value,
        resolveUrl: (song, quality) async {
          if (!active()) return null;
          final result = await api.getSongUrlWithFallback(
            song.id,
            quality: quality,
            albumId: song.albumId,
            albumAudioId: song.albumAudioId,
          );
          // Never label a downgraded stream with the requested quality.
          if (!active() || result == null || result.isTrial ||
              result.quality != quality) {
            return null;
          }
          return result.url;
        },
      );
    } catch (_) {
      // Optional background work must never interrupt the current session.
    }
  }

  void dispose() {
    _disposed = true;
    _startup.cancel();
    _lifecycle?.dispose();
    _favorites.removeListener(_sync);
  }
}
