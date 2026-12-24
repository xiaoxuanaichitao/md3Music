import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/collection_cover_store.dart';

typedef StudioOrganicCoverKind = CollectionCoverKey;

class StudioOrganicCover extends StatelessWidget {
  const StudioOrganicCover({super.key, required this.kind, this.size});
  final StudioOrganicCoverKind kind;
  final double? size;

  @override
  Widget build(BuildContext context) {
    if (size != null) return _cover(size!);
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (_, box) => _cover(box.biggest.shortestSide),
      ),
    );
  }

  Widget _cover(double size) {
    final icon = const [
      Icons.favorite_rounded,
      Icons.download_done_rounded,
      Icons.inventory_2_rounded,
      Icons.cloud_rounded,
      Icons.folder_rounded,
      Icons.history_rounded,
    ][kind.index];
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * .18),
        child: CustomPaint(
          painter: _OrganicPainter(kind),
          child: FractionallySizedBox(
            widthFactor: .4,
            heightFactor: .4,
            child: FittedBox(
              child: Icon(
                icon,
                color: Colors.white,
                shadows: const [Shadow(blurRadius: 6, color: Colors.black38)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrganicPainter extends CustomPainter {
  const _OrganicPainter(this.kind);
  final StudioOrganicCoverKind kind;
  static const palettes = [
    [0xffff87a7, 0xffce0867, 0xff93035b, 0xffff487e],
    [0xffc8ff43, 0xff4841d5, 0xff262078, 0xff918bff],
    [0xff71ffcb, 0xff008f69, 0xff00544b, 0xff21d598],
    [0xff7ce9ff, 0xff137ae8, 0xff1043ac, 0xff34caff],
    [0xffffde61, 0xffe6690b, 0xffa23a12, 0xffffae27],
    [0xffe195ff, 0xff833bd8, 0xff461198, 0xffae72ff],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final colors = palettes[kind.index].map(Color.new).toList();
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    Paint fill(int a, int b) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors[a], colors[b]],
      ).createShader(bounds);
    canvas.drawRect(bounds, fill(0, 1));
    canvas.translate(50, 50);
    canvas.rotate((kind.index - 2) * math.pi / 10);
    canvas.translate(-50, -50);
    canvas.drawPath(
      Path()
        ..moveTo(-25, 54)
        ..cubicTo(17, 67, 8, 3, 59, 21)
        ..cubicTo(101, 39, 92, -16, 125, -17)
        ..lineTo(125, 125)
        ..lineTo(-25, 125)
        ..close(),
      fill(1, 2),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-25, 48)
        ..cubicTo(25, 28, 9, 102, 73, 76)
        ..quadraticBezierTo(112, 51, 125, 82)
        ..lineTo(125, 125)
        ..lineTo(-25, 125)
        ..close(),
      fill(2, 3),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-25, 102)
        ..cubicTo(35, 56, 64, 135, 125, 55)
        ..lineTo(125, 125)
        ..lineTo(-25, 125)
        ..close(),
      fill(3, 0),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrganicPainter old) => old.kind != kind;
}
