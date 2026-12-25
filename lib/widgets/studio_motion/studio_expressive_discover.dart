import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../data/models/song.dart';
import '../../core/utils/app_toast.dart';
import '../smart_artwork_image.dart';

Widget _art(Song song, double size) => SmartArtworkImage(
  artworkUri: song.artworkUri,
  songId: song.id,
  fallbackFilePath: song.localPath,
  size: size,
  borderRadius: 0,
);
Widget _line(
  String value,
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w500,
}) => Text(
  value,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: size,
    height: 1.2,
    color: color,
    fontWeight: weight,
  ),
);

class StudioHeroPair extends StatelessWidget {
  const StudioHeroPair({super.key, required this.daily, required this.station});
  final Widget daily, station;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 192,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: daily),
        const SizedBox(width: 20),
        Expanded(child: station),
      ],
    ),
  );
}

class StudioDailyFanHeroCard extends StatelessWidget {
  const StudioDailyFanHeroCard({
    super.key,
    required this.songs,
    required this.onPlay,
    required this.onOpen,
  });
  final List<Song> songs;
  final VoidCallback onPlay, onOpen;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final covers = songs.take(3).toList().reversed.toList();
    const spots = [(224, 4, -9), (160, -6, 6), (104, 2, -3)];
    return Material(
      color: cs.brightness == Brightness.dark
          ? const Color(0xff18181b)
          : const Color(0xfff4f6f5),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: SizedBox(
          height: 148,
          child: LayoutBuilder(
            builder: (_, box) {
              final wide = box.maxHeight >= 192;
              final scale = math.min(
                wide ? 1.18 : .84,
                box.maxWidth * (wide ? .56 : .53) / 288,
              );
              return Stack(
                children: [
                  for (int i = 0; i < covers.length; i++)
                    Builder(
                      builder: (_) {
                        final (x, y, angle) = spots[3 - covers.length + i];
                        return Positioned(
                          right: (x - 64) * scale - 10,
                          top:
                              (wide ? box.maxHeight / 2 : 70) +
                              (y - 64) * scale,
                          child: Transform.rotate(
                            angle: angle * math.pi / 180,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black54,
                                    offset: Offset(0, 6),
                                    blurRadius: 18,
                                    spreadRadius: -4,
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _art(covers[i], 128 * scale),
                            ),
                          ),
                        );
                      },
                    ),
                  Positioned(
                    left: 18,
                    right: 288 * scale,
                    top: 10,
                    bottom: 10,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _line('每天更新', 12, color: cs.onSurfaceVariant),
                          _line(
                            '每日推荐',
                            25,
                            color: cs.onSurface,
                            weight: FontWeight.w900,
                          ),
                          _line(
                            songs.isEmpty
                                ? '等待推荐'
                                : '从《${songs.first.displayName}》听起',
                            12,
                            color: cs.onSurfaceVariant,
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                            ),
                            onPressed: songs.isEmpty ? null : onPlay,
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                            ),
                            label: const Text('播放'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class StudioStationMeltHeroCard extends StatelessWidget {
  const StudioStationMeltHeroCard({
    super.key,
    required this.song,
    required this.playing,
    required this.onPlay,
    this.onNext,
    this.favorite,
    this.guest = false,
    this.onDislike,
    this.onOpen,
  });
  final Song? song;
  final bool playing;
  final bool guest;
  final VoidCallback onPlay;
  final VoidCallback? onNext;
  final VoidCallback? onDislike, onOpen;
  final Widget? favorite;
  @override
  Widget build(BuildContext context) {
    const base = Color(0xff161618);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 138,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: base),
            if (song != null)
              LayoutBuilder(
                builder: (_, c) => FittedBox(
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.25),
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox.square(
                    dimension: c.maxWidth,
                    child: _art(song!, c.maxWidth),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [base, base, Color(0x9e161618), Color(0x00161618)],
                  stops: [0, .36, .62, 1],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00161618), Color(0x6b161618)],
                  stops: [.5, 1],
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 12, 6),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.12,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _MotionMark(playing: playing),
                            const SizedBox(width: 7),
                            _line('私人漫游', 12, color: Colors.white),
                          ],
                        ),
                        FractionallySizedBox(
                          widthFactor: .7,
                          child: _line(
                            guest ? '登录后开启私人漫游' : song?.displayName ?? '开启私人漫游',
                            21,
                            color: Colors.white,
                            weight: FontWeight.w800,
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: .65,
                          child: _line(
                            song?.artist ?? '私人 FM',
                            12,
                            color: Colors.white70,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: base,
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                ),
                                onPressed: onPlay,
                                icon: Icon(
                                  playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                                label: Text(
                                  guest
                                      ? '登录'
                                      : playing
                                      ? '暂停'
                                      : '漫游',
                                ),
                              ),
                              for (final button in [
                                if (onNext != null)
                                  IconButton(
                                    tooltip: '下一首',
                                    onPressed: onNext,
                                    icon: const Icon(Icons.skip_next_rounded),
                                  ),
                                ?favorite,
                                if (onDislike != null)
                                  IconButton(
                                    tooltip: '不喜欢',
                                    onPressed: onDislike,
                                    icon: const Icon(
                                      Icons.thumb_down_outlined,
                                      size: 19,
                                    ),
                                  ),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: CircleAvatar(
                                    radius: 19,
                                    backgroundColor: Colors.white24,
                                    foregroundColor: Colors.white,
                                    child: IconButtonTheme(
                                      data: IconButtonThemeData(
                                        style: IconButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          padding: EdgeInsets.zero,
                                        ),
                                      ),
                                      child: button,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// A null face denotes the station's equalizer. Only an active station repeats.
class _MotionMark extends StatefulWidget {
  const _MotionMark({this.playing = false, this.face});
  final bool playing;
  final int? face;
  @override
  State<_MotionMark> createState() => _MotionMarkState();
}

class _MotionMarkState extends State<_MotionMark>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  bool enabled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();
  @override
  void didUpdateWidget(_MotionMark old) {
    super.didUpdateWidget(old);
    _sync(roll: widget.face != old.face);
  }

  void _sync({bool roll = false}) {
    final state = WidgetsBinding.instance.lifecycleState;
    if (!enabled || state != null && state != AppLifecycleState.resumed) {
      controller.reset();
      return;
    }
    if (widget.face != null) {
      if (roll) controller.forward(from: 0);
      return;
    }
    if (!widget.playing) {
      controller.reset();
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final face = widget.face;
    return AnimatedBuilder(
      animation: controller,
      child: face == null
          ? null
          : CustomPaint(
              size: const Size.square(50),
              painter: _DicePainter(
                face,
                Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
      builder: (_, child) {
        final t = controller.value;
        if (child != null) {
          return Transform.rotate(
            angle: Curves.easeOutBack.transform(t) * 2 * math.pi,
            child: child,
          );
        }
        return Row(
          children: [
            for (final h in [6 + 8 * t, 15 - 9 * t, 8 + 4 * t])
              Container(
                width: 3,
                height: h,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        );
      },
    );
  }
}

class StudioSpeedDialGrid extends StatefulWidget {
  final bool? wide;
  const StudioSpeedDialGrid({
    this.wide,
    super.key,
    required this.songs,
    required this.onPlay,
    required this.onMore,
  });
  final List<Song> songs;
  final ValueChanged<int> onPlay;
  final VoidCallback onMore;
  @override
  State<StudioSpeedDialGrid> createState() => _StudioSpeedDialGridState();
}

class _StudioSpeedDialGridState extends State<StudioSpeedDialGrid> {
  int face = 5;
  final random = math.Random();
  void roll() {
    final index = random.nextInt(widget.songs.length);
    setState(() => face = (face + random.nextInt(5)) % 6 + 1);
    showToast('随机播放 · ${widget.songs[index].displayName}');
    widget.onPlay(index);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (widget.songs.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        final wide = widget.wide ?? box.maxWidth >= 740;
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _line(
                    '快速重温',
                    21,
                    color: cs.onSurface,
                    weight: FontWeight.w800,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '查看更多',
                  onPressed: widget.onMore,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              primary: false,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              crossAxisCount: wide ? 6 : 3,
              childAspectRatio: 1,
              crossAxisSpacing: wide ? 10 : 8,
              mainAxisSpacing: wide ? 10 : 8,
              children: [
                for (final (i, song) in widget.songs.take(wide ? 11 : 8).indexed)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        LayoutBuilder(
                          builder: (_, box) => _art(song, box.maxWidth),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                              stops: [.46, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 9,
                          right: 8,
                          bottom: 9,
                          child: _line(
                            song.displayName,
                            13,
                            color: Colors.white,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            focusColor: Colors.transparent,
                            onTap: () => widget.onPlay(i),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (wide)
                  for (
                    int i = widget.songs.length;
                    i < (widget.songs.length < 6 ? 5 : 11);
                    i++
                  )
                    const SizedBox.shrink(),
                Material(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: roll,
                    child: Semantics(
                      label: '随机播放，骰子 $face 点',
                      button: true,
                      child: Center(child: _MotionMark(face: face)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DicePainter extends CustomPainter {
  const _DicePainter(this.face, this.color);
  final int face;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(13)),
      paint,
    );
    paint.style = PaintingStyle.fill;
    final step = (size.width - 26) / 2;
    for (final i in const [
      [4],
      [0, 8],
      [0, 4, 8],
      [0, 2, 6, 8],
      [0, 2, 4, 6, 8],
      [0, 2, 3, 5, 6, 8],
    ][face - 1]) {
      canvas.drawCircle(
        Offset(13 + step * (i % 3), 13 + step * (i ~/ 3)),
        3.8,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DicePainter old) =>
      face != old.face || color != old.color;
}
