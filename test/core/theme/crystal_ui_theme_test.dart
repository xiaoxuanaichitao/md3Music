import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/theme/app_theme.dart';
import 'package:md3music/core/theme/crystal_ui_theme.dart';
import 'package:md3music/core/widgets/crystal_ui_elements.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/data/repositories/settings_repository.dart';
import 'package:md3music/modules/crystal_ui/crystal_app_shell.dart';
import 'package:md3music/modules/crystal_ui/crystal_discover_widgets.dart';
import 'package:md3music/modules/crystal_ui/crystal_ui_kit.dart';
import 'package:md3music/providers/grid_columns_provider.dart';
import 'package:md3music/providers/tab_config_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/widgets/column_toggle_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const legacyKey = 'settings_crystal_ui_enabled';

  group('CrystalUiTheme', () {
    test('浅色与深色模式生成雪花石膏/曜石绯红主题且带切角几何', () {
      final light = AppTheme.lightThemeFromSeed(
        AppTheme.defaultSeedColor,
        crystalUi: true,
      );
      final dark = AppTheme.darkThemeFromSeed(
        AppTheme.defaultSeedColor,
        crystalUi: true,
      );
      final oled = AppTheme.darkThemeFromSeed(
        AppTheme.defaultSeedColor,
        useOledBlack: true,
        crystalUi: true,
      );

      expect(light.colorScheme.surface, CrystalPalette.lightCanvas);
      expect(light.colorScheme.primary, CrystalPalette.lightCrimson);
      expect(light.textTheme.titleLarge?.fontWeight, FontWeight.w500);
      expect(light.listTileTheme.titleTextStyle?.fontWeight, FontWeight.w500);
      expect(light.cardTheme.shape, isA<BeveledRectangleBorder>());
      expect(light.dialogTheme.shape, isA<BeveledRectangleBorder>());
      expect(light.splashColor, Colors.transparent);
      expect(light.highlightColor, Colors.transparent);
      expect(
        light.navigationBarTheme.overlayColor?.resolve({WidgetState.pressed}),
        Colors.transparent,
      );

      // 显式传入默认绯红时保持原色不漂移
      final explicitCrimson = AppTheme.lightThemeFromSeed(
        AppTheme.defaultSeedColor,
        crystalUi: true,
        crystalAccentSeed: CrystalPalette.lightCrimson,
      );
      expect(explicitCrimson.colorScheme.primary, CrystalPalette.lightCrimson);

      expect(dark.colorScheme.surface, CrystalPalette.darkCanvas);
      expect(dark.colorScheme.primary, CrystalPalette.darkCrimson);
      expect(dark.cardTheme.shape, isA<BeveledRectangleBorder>());

      expect(oled.colorScheme.surface, Colors.black);

      // 支持自定义/动态主题色换色，同时保留雪花石膏底与切角几何
      final sapphire = AppTheme.lightThemeFromSeed(
        AppTheme.defaultSeedColor,
        crystalUi: true,
        crystalAccentSeed: const Color(0xFF0061A4),
      );
      expect(sapphire.colorScheme.surface, CrystalPalette.lightCanvas);
      expect(sapphire.colorScheme.primary, isNot(CrystalPalette.lightCrimson));
      expect(
        HSLColor.fromColor(sapphire.colorScheme.primary).hue,
        closeTo(HSLColor.fromColor(const Color(0xFF0061A4)).hue, 2.0),
      );
    });

    test('SettingsRepository 忽略旧版绯晶开关，写入时清除旧键', () async {
      SharedPreferences.setMockInitialValues({legacyKey: true});
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository();

      expect(await repo.getCrystalUiEnabled(), isFalse);
      await repo.setCrystalUiEnabled(true);
      expect(prefs.containsKey(legacyKey), isFalse);
      expect(await repo.getCrystalUiEnabled(), isFalse);
      await prefs.setBool(legacyKey, false);
      await repo.setCrystalUiEnabled(false);
      expect(prefs.containsKey(legacyKey), isFalse);
    });

    testWidgets('ThemeProvider 启动时清除旧开关，尝试开启后仍保持关闭', (tester) async {
      SharedPreferences.setMockInitialValues({legacyKey: true});
      final prefs = await SharedPreferences.getInstance();
      final theme = ThemeProvider();
      addTearDown(theme.dispose);

      expect(theme.crystalUiEnabled, isFalse);
      await tester.pump();
      await theme.windowsSettingsReady;
      expect(prefs.containsKey(legacyKey), isFalse);
      expect(theme.crystalUiEnabled, isFalse);
      await theme.setCrystalUiEnabled(true);
      expect(theme.crystalUiEnabled, isFalse);
      expect(prefs.containsKey(legacyKey), isFalse);
    });

    test('收藏和搜索默认单列，双列偏好独立持久化且不改变网格列数', () async {
      SharedPreferences.setMockInitialValues({'grid_columns': 5});
      final repo = SettingsRepository();

      expect(await repo.getFavoritesTwoColumn(), isFalse);
      expect(await repo.getSearchTwoColumn(), isFalse);
      await repo.setFavoritesTwoColumn(true);
      expect(await repo.getFavoritesTwoColumn(), isTrue);
      expect(await repo.getSearchTwoColumn(), isFalse);
      await repo.setSearchTwoColumn(true);
      await repo.setFavoritesTwoColumn(false);
      expect(await repo.getFavoritesTwoColumn(), isFalse);
      expect(await repo.getSearchTwoColumn(), isTrue);

      final grid = GridColumnsProvider();
      addTearDown(grid.dispose);
      await grid.settingsReady;
      expect(grid.gridColumns, 5);
    });

    testWidgets('ColumnToggleButton 点击后切换图标与目标列数提示', (tester) async {
      var twoColumn = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ColumnToggleButton(
                twoColumn: twoColumn,
                onToggle: () => setState(() => twoColumn = !twoColumn),
              ),
            ),
          ),
        ),
      );

      final button = find.byType(IconButton);
      expect(tester.widget<IconButton>(button).tooltip, '切换为双列显示');
      expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(button).tooltip, '切换为单列显示');
      expect(find.byIcon(Icons.view_stream_outlined), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(twoColumn, isFalse);
    });

    testWidgets('CrystalUiPreviewCard 与背景正常渲染，点击预览按钮触发回调', (
      tester,
    ) async {
      var toggleRequested = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightThemeFromSeed(
            AppTheme.defaultSeedColor,
            crystalUi: true,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                const Positioned.fill(child: CrystalAmbientBackground()),
                Center(
                  child: CrystalUiPreviewCard(
                    enabled: false,
                    onToggle: () => toggleRequested = true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('CONTINUE'), findsOneWidget);
      expect(find.text('DISCOVER'), findsOneWidget);
      await tester.tap(find.text('CONTINUE'));
      await tester.pump();
      expect(toggleRequested, isTrue);
    });

    testWidgets('绯晶发现页组件与动态主页管理标签映射正常渲染', (tester) async {
      final mapped = [
        for (final t in const [
          TabItem(id: 'discover', label: '发现'),
          TabItem(id: 'launchpad', label: 'LaunchPad'),
          TabItem(id: 'fm', label: '私人FM'),
          TabItem(id: 'coverflow', label: '封面流'),
          TabItem(id: 'charts', label: '排行榜'),
          TabItem(id: 'search', label: '搜索'),
        ])
          crystalNavTabFor(t),
      ];
      expect(mapped.map((m) => m.enLabel).toList(), [
        'DISCOVER',
        'LAUNCH',
        'FM',
        'COVERFLOW',
        'CHARTS',
        'SEARCH',
      ]);
      expect(mapped.map((m) => m.zhLabel).toList(), [
        '发现',
        'LaunchPad',
        '私人FM',
        '封面流',
        '排行榜',
        '搜索',
      ]);

      final song = Song(
        id: 'c1',
        title: '简单爱',
        artist: '周杰伦',
        album: '范特西',
        duration: const Duration(minutes: 4, seconds: 30),
        isOnline: true,
      );
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightThemeFromSeed(
            AppTheme.defaultSeedColor,
            crystalUi: true,
          ),
          home: Scaffold(
            body: Column(
              children: [
                const CrystalDiscoverStatusPill(),
                const CrystalDiscoverSectionHeader(title: '每日推荐'),
                CrystalDiscoverTrackRow(
                  index: 1,
                  song: song,
                  onTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('TIANLE // 绯晶雅韵'), findsOneWidget);
      expect(find.text('DAILY // '), findsOneWidget);
      expect(find.text('简单爱'), findsOneWidget);
      await tester.tap(find.text('简单爱'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('CrystalUiKit 全站通用组件与单/双列切换按钮可正常渲染并响应交互', (
      tester,
    ) async {
      var twoColumn = false;
      var chipTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightThemeFromSeed(
            AppTheme.defaultSeedColor,
            crystalUi: true,
          ),
          home: Scaffold(
            body: Column(
              children: [
                const CrystalSectionHeader(
                  title: '我创建的歌单',
                  enTag: 'CREATED',
                  count: 14,
                ),
                CrystalColumnToggleButton(
                  twoColumn: twoColumn,
                  onToggle: () => twoColumn = !twoColumn,
                ),
                CrystalBeveledCard(
                  child: CrystalArtworkFrame(
                    size: 40,
                    child: const SizedBox.expand(),
                  ),
                ),
                CrystalTagChip(
                  label: '周杰伦',
                  selected: true,
                  onTap: () => chipTapped = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('CREATED // '), findsOneWidget);
      expect(find.text('我创建的歌单'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      await tester.tap(find.byType(ColumnToggleButton));
      await tester.pump();
      expect(twoColumn, isTrue);
      expect(find.text('周杰伦'), findsOneWidget);
      await tester.tap(find.text('周杰伦'));
      await tester.pump();
      expect(chipTapped, isTrue);
    });
  });
}
