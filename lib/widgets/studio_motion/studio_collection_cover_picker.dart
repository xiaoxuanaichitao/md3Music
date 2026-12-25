import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/utils/app_toast.dart';
import '../../data/repositories/collection_cover_store.dart';
import '../smart_artwork_image.dart';
import 'studio_glass.dart';
import 'studio_organic_cover.dart';

class CollectionCoverCandidate {
  const CollectionCoverCandidate({
    required this.label,
    this.artworkUri,
    this.songId,
    this.fallbackFilePath,
  });
  final String label;
  final String? artworkUri, songId, fallbackFilePath;

  String? get identity {
    for (final value in [artworkUri, fallbackFilePath, songId]) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }
}

Future<void> showCollectionCoverPicker(
  BuildContext context, {
  required String collectionKey,
  required String title,
  required List<CollectionCoverCandidate> candidates,
}) async {
  final seen = <String>{};
  final items = candidates
      .where((c) => c.identity != null && seen.add(c.identity!))
      .toList();
  bool busy = false;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheet) {
      Future<void> save(CollectionCoverOverride value) async {
        if (busy) return;
        busy = true;
        try {
          final old = CollectionCoverStore.getCached(collectionKey)?.localPath;
          if (value.source == CollectionCoverSource.localFile) {
            final picked = await ImagePicker().pickImage(
              source: ImageSource.gallery,
              maxWidth: 1600,
              maxHeight: 1600,
            );
            if (picked == null || !sheet.mounted) return;
            final dir = await getApplicationDocumentsDirectory();
            final file = File(
              '${dir.path}/collection_cover_${DateTime.now().microsecondsSinceEpoch}.jpg',
            );
            await picked.saveTo(file.path);
            value = CollectionCoverOverride(
              source: CollectionCoverSource.localFile,
              localPath: file.path,
            );
          }
          await CollectionCoverStore.setOverride(collectionKey, value);
          if (sheet.mounted && ModalRoute.of(sheet)?.isCurrent == true) {
            Navigator.pop(sheet);
          }
          showToast('已更新「$title」封面');
          if (old != null) {
            try {
              final dir = await getApplicationDocumentsDirectory();
              if (old.startsWith('${dir.path}/collection_cover_') &&
                  File(old).parent.path == dir.path) {
                await File(old).delete();
              }
            } catch (_) {}
          }
        } catch (_) {
          showToast('封面更新失败，请重试');
        } finally {
          busy = false;
        }
      }

      Widget action(
        IconData icon,
        String label,
        CollectionCoverSource source,
      ) => Expanded(
        child: TextButton(
          onPressed: () => save(CollectionCoverOverride(source: source)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon),
              const SizedBox(height: 6),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
      return SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: .68,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    Text(
                      '更换「$title」封面',
                      style: Theme.of(sheet).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        action(
                          Icons.photo_library_outlined,
                          '从相册选图',
                          CollectionCoverSource.localFile,
                        ),
                        action(
                          Icons.restore,
                          '恢复自动封面',
                          CollectionCoverSource.auto,
                        ),
                        action(
                          Icons.category_outlined,
                          '使用抽象矢量图',
                          CollectionCoverSource.vector,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final c = items[i];
                    return Semantics(
                      label: c.label,
                      button: true,
                      child: InkWell(
                        onTap: () => save(
                          CollectionCoverOverride(
                            source: c.artworkUri?.startsWith('http') == true
                                ? CollectionCoverSource.networkUri
                                : CollectionCoverSource.songId,
                            artworkUri: c.artworkUri,
                            songId: c.songId,
                            fallbackFilePath: c.fallbackFilePath,
                          ),
                        ),
                        child: LayoutBuilder(
                          builder: (_, box) => SmartArtworkImage(
                            size: box.maxWidth,
                            borderRadius: 18,
                            artworkUri: c.artworkUri,
                            songId: c.songId,
                            fallbackFilePath: c.fallbackFilePath,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class StudioCollectionCoverTile extends StatelessWidget {
  const StudioCollectionCoverTile({
    super.key,
    required this.kind,
    this.collectionKey,
    this.autoArtworkUri,
    this.autoSongId,
    this.autoFallbackPath,
  });
  final StudioOrganicCoverKind kind;
  final String? collectionKey, autoArtworkUri, autoSongId, autoFallbackPath;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: CollectionCoverStore.revision,
    builder: (context, _, child) {
      final custom = CollectionCoverStore.getCached(collectionKey ?? kind.name);
      const radius = BorderRadius.all(Radius.circular(18));
      return AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          foregroundDecoration: studioCoverBorder(
            Theme.of(context).colorScheme,
            18,
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (_, box) {
              final vector = StudioOrganicCover(kind: kind);
              Widget art(String? uri, String? id, String? path) {
                if ([
                  uri,
                  id,
                  path,
                ].every((s) => s == null || s.trim().isEmpty)) {
                  return vector;
                }
                return SmartArtworkImage(
                  size: box.maxWidth,
                  borderRadius: 0,
                  artworkUri: uri,
                  songId: id,
                  fallbackFilePath: path,
                );
              }

              Widget auto() =>
                  art(autoArtworkUri, autoSongId, autoFallbackPath);
              switch (custom?.source) {
                case CollectionCoverSource.vector:
                  return vector;
                case CollectionCoverSource.networkUri:
                case CollectionCoverSource.songId:
                  return art(
                    custom!.artworkUri,
                    custom.songId,
                    custom.fallbackFilePath,
                  );
                case CollectionCoverSource.localFile:
                  final path = custom?.localPath;
                  if (path == null) return auto();
                  return Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => auto(),
                  );
                default:
                  return auto();
              }
            },
          ),
        ),
      );
    },
  );
}
