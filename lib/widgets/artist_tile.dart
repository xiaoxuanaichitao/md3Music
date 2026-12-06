import 'package:material_ui/material_ui.dart';

import '../data/models/artist.dart';
import '../modules/crystal_ui/crystal_ui_kit.dart';
import 'smart_artwork_image.dart';

class ArtistTile extends StatelessWidget {
  final Artist artist;
  final VoidCallback? onTap;

  const ArtistTile({
    super.key,
    required this.artist,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bool crystal = isCrystalUi(context);

    if (crystal) {
      return CrystalBeveledCard(
        onTap: onTap,
        bevel: 7,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CrystalAvatarFrame(
              child: SmartArtworkImage(
                artworkUri: artist.artworkUri,
                size: 42,
                borderRadius: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${artist.songCount} 首歌曲 · ${artist.albumCount} 张专辑',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                      letterSpacing: 0.25,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      );
    }

    return ListTile(
      leading: SizedBox(
        width: 48,
        height: 48,
        child: SmartArtworkImage(
          artworkUri: artist.artworkUri,
          size: 48,
          borderRadius: 24,
        ),
      ),
      title: Text(
        artist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${artist.songCount} 首歌曲 · ${artist.albumCount} 张专辑',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
      ),
      onTap: onTap,
    );
  }
}
