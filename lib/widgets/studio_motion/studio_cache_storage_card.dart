import 'dart:io';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/services/audio_micro_cache_service.dart';
import '../../services/depth_cover_service.dart';

class StudioCacheStorageCard extends StatelessWidget {
  const StudioCacheStorageCard({
    super.key,
    required this.audioBytes,
    required this.limitBytes,
    required this.imageBytes,
    required this.otherBytes,
    this.onOpen,
  });
  final int audioBytes, limitBytes, imageBytes, otherBytes;
  final VoidCallback? onOpen;
  static String _size(int n, {bool limit = false}) => n >= 1 << 30
      ? '${(n / (1 << 30)).toStringAsFixed(limit ? 1 : 2)} GB'
      : n > 0 && n < 1 << 20
      ? formatAudioCacheBytes(n)
      : '${(n / (1 << 20)).round()} MB';
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final segments = [
      ('音频', audioBytes, cs.primary),
      ('图片', imageBytes, Colors.blue),
      ('其他', otherBytes, Colors.amber),
    ];
    final used = audioBytes + imageBytes + otherBytes;
    final total = math.max(limitBytes, math.max(used, 1));
    int scaled(int bytes) =>
        bytes <= 0 ? 0 : math.max(12, ((bytes / total) * 1000).round());
    final flexes = [for (final (_, n, _) in segments) scaled(n)];
    final usedFlex = flexes.fold<int>(0, (a, b) => a + b);
    final freeFlex = math.max(0, 1000 - usedFlex);
    return Material(
      color: dark ? const Color(0xFF18181B) : const Color(0xFFF4F6F5),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '离线微缓存',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                if (onOpen != null)
                  TextButton(onPressed: onOpen, child: const Text('查看内容 ›')),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  _size(audioBytes),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '/ ${_size(limitBytes, limit: true)} 上限',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 12,
                child: ColoredBox(
                  color: dark
                      ? Colors.white.withValues(alpha: .08)
                      : Colors.black.withValues(alpha: .07),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < segments.length; i++)
                        if (flexes[i] > 0)
                          Expanded(
                            flex: flexes[i],
                            child: ColoredBox(
                              key: ValueKey('cache-${segments[i].$1}'),
                              color: segments[i].$3,
                            ),
                          ),
                      if (freeFlex > 0) Spacer(flex: freeFlex),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final (name, n, color) in segments)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 9, color: color),
                      const SizedBox(width: 4),
                      Text(
                        '$name ${formatAudioCacheBytes(n)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class StudioLiveCacheStorage extends StatefulWidget {
  const StudioLiveCacheStorage({super.key, required this.service, this.onOpen});
  final AudioMicroCacheService service;
  final VoidCallback? onOpen;
  @override
  State<StudioLiveCacheStorage> createState() => _StudioLiveCacheStorageState();
}

class _StudioLiveCacheStorageState extends State<StudioLiveCacheStorage> {
  int images = 0, other = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.service.init();
    } catch (_) {
      return;
    }
    int bytes = 0;
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/${DefaultCacheManager.key}');
      if (await dir.exists()) {
        await for (final file in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (!mounted) return;
          if (file is File) {
            try {
              bytes += await file.length();
            } on FileSystemException {
              continue;
            }
          }
        }
      }
    } on Exception {
      /* Cache directories may be unavailable during startup. */
    }
    int depth = 0;
    try {
      depth = await DepthCoverService.instance.cache.cacheSizeBytes();
    } on Exception {
      /* Optional depth cache. */
    }
    if (!mounted) return;
    setState(() {
      images = bytes;
      other = depth;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.service,
    builder: (_, _) => StudioCacheStorageCard(
      audioBytes: widget.service.cachedBytes,
      limitBytes: widget.service.maxCacheBytes,
      imageBytes: images,
      otherBytes: other,
      onOpen: widget.onOpen,
    ),
  );
}
