import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/theme/app_theme.dart';
import 'package:md3music/widgets/seed_color_picker.dart';

void main() {
  test('桃音七色以桃音粉开头，默认色仍为海盐蓝', () {
    expect(AppTheme.presetSeedColors, hasLength(7));
    expect(AppTheme.presetSeedColors.toSet(), hasLength(7));
    expect(AppTheme.presetSeedColors.first, const Color(0xFFE85D88));
    expect(AppTheme.defaultSeedColor, const Color(0xFF0061A4));
    expect(AppTheme.presetSeedColors[2], AppTheme.defaultSeedColor);
    expect(AppTheme.presetSeedColorNames, [
      '桃音粉',
      '绯桃红',
      '海盐蓝',
      '青梅绿',
      '暮樱紫',
      '暖杏橘',
      '墨玉灰',
    ]);
  });

  testWidgets('两行四列按顺序提示色名，点击预设色返回对应颜色', (tester) async {
    Color? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SeedColorPicker(
            currentColor: AppTheme.defaultSeedColor,
            onSelected: (color) => picked = color,
          ),
        ),
      ),
    );

    final swatches = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Tooltip),
    );
    expect(tester.widgetList<Tooltip>(swatches).map((t) => t.message), [
      ...AppTheme.presetSeedColorNames,
      '自定义颜色',
    ]);
    final first = tester.getCenter(swatches.first);
    expect(tester.getCenter(swatches.at(3)).dy, first.dy);
    expect(tester.getCenter(swatches.at(4)).dx, first.dx);
    expect(tester.getCenter(swatches.at(4)).dy, greaterThan(first.dy));
    expect(find.byIcon(Icons.colorize), findsOneWidget);
    for (final (i, color) in AppTheme.presetSeedColors.indexed) {
      await tester.tap(swatches.at(i));
      expect(picked, color);
    }
  });
}
