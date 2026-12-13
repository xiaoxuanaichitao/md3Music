import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/modules/player/widgets/vinyl_turntable.dart';

Widget _host({
  required bool playing,
  double size = 280,
  bool reduced = false,
  VoidCallback? onTap,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Center(
      child: VinylTurntable(
        isPlaying: playing,
        size: size,
        accentColor: const Color(0xffffb59c),
        artwork: const ColoredBox(color: Colors.blue),
        onTap: onTap,
      ),
    ),
  ),
);

double _turns(WidgetTester tester, {bool arm = false}) {
  final rotations = tester.widgetList<RotationTransition>(
    find.descendant(
      of: find.byType(VinylTurntable),
      matching: find.byType(RotationTransition),
    ),
  );
  return (arm ? rotations.last : rotations.first).turns.value;
}

void main() {
  testWidgets('不同尺寸和播放状态无溢出，唱片可点击', (tester) async {
    var taps = 0;
    for (final size in [84.0, 200.0, 360.0]) {
      for (final playing in [false, true]) {
        await tester.pumpWidget(
          _host(playing: playing, size: size, onTap: () => taps++),
        );
        await tester.pump(const Duration(milliseconds: 500));
        final deck = find.byType(VinylTurntable);
        expect(tester.getSize(deck), Size.square(size));
        expect(
          tester.getSize(find.byType(ClipOval)).width,
          closeTo(size * 0.91 * 0.54, 0.01),
        );
        await tester.tap(deck);
        expect(tester.takeException(), isNull);
      }
    }
    expect(taps, 6);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('唱臂平滑落针和归位，唱片暂停保留相位并从原位续转', (tester) async {
    await tester.pumpWidget(_host(playing: false));
    expect(_turns(tester, arm: true), 0);
    await tester.pumpWidget(_host(playing: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 210));
    final halfway = _turns(tester, arm: true);
    await tester.pump(const Duration(milliseconds: 210));
    final playing = _turns(tester, arm: true);
    expect(halfway, greaterThan(0));
    expect(halfway, lessThan(playing));
    await tester.pump(const Duration(milliseconds: 10580));
    expect(_turns(tester), closeTo(0.5, 0.001));

    await tester.pumpWidget(_host(playing: false));
    final paused = _turns(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 210));
    expect(_turns(tester, arm: true), inExclusiveRange(0, playing));
    await tester.pump(const Duration(seconds: 2));
    expect(_turns(tester, arm: true), 0);
    expect(_turns(tester), paused);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(_host(playing: true));
    await tester.pump();
    expect(_turns(tester), closeTo(paused, 0.001));
    await tester.pump(const Duration(seconds: 1));
    expect(_turns(tester), greaterThan(paused));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('减少动态效果时唱臂立即就位，唱片静止且没有持续帧', (tester) async {
    await tester.pumpWidget(_host(playing: true, reduced: true));
    final engaged = _turns(tester, arm: true);
    expect(engaged, greaterThan(0));
    await tester.pump(const Duration(seconds: 2));
    expect(_turns(tester), 0);
    expect(_turns(tester, arm: true), engaged);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(_host(playing: false, reduced: true));
    expect(_turns(tester, arm: true), 0);
    await tester.pumpWidget(_host(playing: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final resumed = _turns(tester);
    expect(resumed, greaterThan(0));
    await tester.pumpWidget(_host(playing: true, reduced: true));
    await tester.pump(const Duration(seconds: 1));
    expect(_turns(tester), resumed);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}
