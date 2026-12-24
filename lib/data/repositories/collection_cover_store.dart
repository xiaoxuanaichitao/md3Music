import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CollectionCoverKey { liked, cached, archive, cloud, local, recent }

enum CollectionCoverSource { auto, networkUri, localFile, songId, vector }

class CollectionCoverOverride {
  const CollectionCoverOverride({
    required this.source,
    this.artworkUri,
    this.songId,
    this.fallbackFilePath,
    this.localPath,
  });
  final CollectionCoverSource source;
  final String? artworkUri, songId, fallbackFilePath, localPath;

  Map<String, dynamic> toJson() => {
    'source': source.name,
    if (artworkUri != null) 'artworkUri': artworkUri,
    if (songId != null) 'songId': songId,
    if (fallbackFilePath != null) 'fallbackFilePath': fallbackFilePath,
    if (localPath != null) 'localPath': localPath,
  };

  factory CollectionCoverOverride.fromJson(Map<String, dynamic> json) =>
      CollectionCoverOverride(
        source: CollectionCoverSource.values.byName(json['source']),
        artworkUri: json['artworkUri'],
        songId: json['songId'],
        fallbackFilePath: json['fallbackFilePath'],
        localPath: json['localPath'],
      );
}

abstract final class CollectionCoverStore {
  static const _key = 'collection_custom_covers_v1';
  static final revision = ValueNotifier<int>(0);
  static Map<String, CollectionCoverOverride> _cache = {};
  static Future<void>? _pending;

  static CollectionCoverOverride? getCached(String key) => _cache[key];

  static Future<Map<String, CollectionCoverOverride>> loadAll() async {
    await _pending;
    final prefs = await SharedPreferences.getInstance();
    _cache = _read(prefs);
    return Map.unmodifiable(_cache);
  }

  static Map<String, CollectionCoverOverride> _read(SharedPreferences prefs) {
    final result = <String, CollectionCoverOverride>{};
    try {
      final map = jsonDecode(prefs.getString(_key) ?? '{}');
      if (map is Map<String, dynamic>) {
        for (final entry in map.entries) {
          try {
            result[entry.key] = CollectionCoverOverride.fromJson(entry.value);
          } catch (_) {
            /* 单项损坏不影响其他集合。 */
          }
        }
      }
    } on FormatException {
      /* 损坏的 JSON 按自动封面处理。 */
    }
    return result;
  }

  static Future<void> clearOverride(String key) => _write(key, null);
  static Future<void> setOverride(String key, CollectionCoverOverride value) =>
      _write(key, value.source == CollectionCoverSource.auto ? null : value);

  static Future<void> _write(String key, CollectionCoverOverride? value) {
    final operation = (_pending ?? Future<void>.value()).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final next = _read(prefs);
      if (value == null) {
        next.remove(key);
      } else {
        next[key] = value;
      }
      if (!await prefs.setString(_key, jsonEncode(next))) {
        throw StateError('封面保存失败');
      }
      _cache = next;
      revision.value++;
    });
    final pending = operation.catchError((Object _) {});
    _pending = pending;
    pending.whenComplete(() {
      if (identical(_pending, pending)) _pending = null;
    });
    return operation;
  }
}
