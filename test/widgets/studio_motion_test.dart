import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/build_flags.dart';
import 'package:md3music/widgets/studio_motion/studio_motion.dart';

const _tile = SizedBox(width: 200, height: 100);

Widget _host(Widget child, {bool reduced = false, bool dark = false}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Theme(
        data: dark ? ThemeData.dark() : ThemeData.light(),
        child: Center(child: child),
      ),
    ),
  );
}

Finder _inside(Type parent, Type type) =>
    find.descendant(of: find.byType(parent), matching: find.byType(type));

void main() {
  testWidgets('镜面跟随拖动，松手归位，点击仍由子控件接收', (tester) async {
    var taps = 0;
    final card = StudioGlareCard(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps++,
        child: _tile,
      ),
    );
    await tester.pumpWidget(_host(card));
    final target = find.byType(StudioGlareCard);
    final center = tester.getCenter(target);
    final drag = await tester.startGesture(center);
    await tester.pump();
    await drag.moveTo(center + const Offset(60, 30));
    await tester.pump(const Duration(milliseconds: 160));
    final transform = _inside(StudioGlareCard, Transform);
    if (!kTvBuild) {
      final matrix = tester.widget<Transform>(transform).transform;
      expect(matrix.entry(0, 2), greaterThan(0));
      expect(matrix.entry(1, 2), greaterThan(0));
      expect(_inside(StudioGlareCard, CustomPaint), findsOneWidget);
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(_inside(StudioGlareCard, CustomPaint), findsNothing);
    if (!kTvBuild) {
      expect(tester.widget<Transform>(transform).transform.entry(0, 2), 0);
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(taps, 1);
    final press = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    await press.cancel();
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(_host(card, reduced: true));
    expect(transform, findsNothing);
    await tester.tap(target);
    await tester.pump();
    expect(taps, 2);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('圆角边框只在播放中推进，暂停或减弱动效立即停帧', (tester) async {
    Future<void> show(bool active, {bool reduced = false}) =>
        tester.pumpWidget(_host(
          StudioMovingBorder(active: active, child: _tile),
          reduced: reduced,
        ));

    await show(false);
    expect(await tester.pumpAndSettle(), 1);
    await show(true);
    await tester.pump(const Duration(milliseconds: 950));
    expect(_inside(StudioMovingBorder, CustomPaint), findsOneWidget);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await show(false);
    expect(tester.binding.transientCallbackCount, 0);
    await show(true);
    await show(true, reduced: true);
    expect(tester.binding.transientCallbackCount, 0);
    expect(await tester.pumpAndSettle(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('微光沿触点绽放并自行清除，不拦截点击', (tester) async {
    var taps = 0;
    final spark = StudioClickSpark(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps++,
        child: _tile,
      ),
    );
    final target = find.byType(StudioClickSpark);
    final rays = _inside(StudioClickSpark, CustomPaint);
    await tester.pumpWidget(_host(spark));
    expect(rays, findsNothing);
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, 1);
    expect(rays, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(rays, findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(rays, findsNothing);
    await tester.pumpWidget(_host(spark, reduced: true));
    await tester.tap(target);
    await tester.pump();
    expect(taps, 3);
    expect(rays, findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('文字扫光仅在启用且允许动效时挂载', (tester) async {
    Future<void> show(bool active, {bool reduced = false}) =>
        tester.pumpWidget(_host(
          StudioShinyText(active: active, child: const Text('桃音')),
          reduced: reduced,
        ));

    await show(false);
    expect(find.byType(ShaderMask), findsNothing);
    expect(await tester.pumpAndSettle(), 1);
    await show(true);
    await tester.pump(const Duration(milliseconds: 720));
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await show(true, reduced: true);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    await show(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    expect(tester.binding.transientCallbackCount, 0);
    await show(false);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('桃音'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('计数从零开始，从旧值更新，减弱动效直接显示终值', (tester) async {
    Future<void> show(int value, {bool reduced = false}) =>
        tester.pumpWidget(_host(
          StudioCountUp(value: value, formatter: (n) => '$n 次'),
          reduced: reduced,
        ));

    await show(100);
    expect(find.text('0 次'), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final text = tester.widget<Text>(find.byType(Text)).data!;
    expect(int.parse(text.split(' ').first), inExclusiveRange(0, 100));
    await tester.pumpAndSettle();
    expect(find.text('100 次'), findsOneWidget);
    await show(42);
    expect(find.text('100 次'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('42 次'), findsOneWidget);
    await show(80);
    await show(6, reduced: true);
    expect(find.text('6 次'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });

  for (final dark in [false, true]) {
    testWidgets('聚光随鼠标进入和离开，深色模式 $dark', (tester) async {
      const card = StudioSpotlightCard(child: _tile);
      await tester.pumpWidget(_host(card, dark: dark));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final center = tester.getCenter(find.byType(StudioSpotlightCard));
      await mouse.moveTo(center);
      await tester.pumpAndSettle();
      await mouse.moveTo(center + const Offset(40, 12));
      await tester.pump();
      final light = _inside(StudioSpotlightCard, CustomPaint);
      expect(light, kTvBuild ? findsNothing : findsOneWidget);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(light, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
