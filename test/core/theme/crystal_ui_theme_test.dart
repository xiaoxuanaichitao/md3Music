import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/theme/app_theme.dart';
import 'package:md3music/core/theme/crystal_ui_theme.dart';
import 'package:md3music/core/widgets/crystal_ui_elements.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/data/repositories/settings_repository.dart';
import 'package:md3music/modules/crystal_ui/crystal_app_shell.dart';
import 'package:md3music/modules/crystal_ui/crystal_discover_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
      expect(light.cardTheme.shape, isA<BeveledRectangleBorder>());
      expect(light.dialogTheme.shape, isA<BeveledRectangleBorder>());
      expect(light.splashColor, Colors.transparent);
      expect(light.highlightColor, Colors.transparent);
      expect(
        light.navigationBarTheme.overlayColor?.resolve({WidgetState.pressed}),
        Colors.transparent,
      );

      expect(dark.colorScheme.surface, CrystalPalette.darkCanvas);
      expect(dark.colorScheme.primary, CrystalPalette.darkCrimson);
      expect(dark.cardTheme.shape, isA<BeveledRectangleBorder>());

      expect(oled.colorScheme.surface, Colors.black);
    });

    test('SettingsRepository 持久化绯晶雅韵 UI 开关', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepository();

      expect(await repo.getCrystalUiEnabled(), isFalse);
      await repo.setCrystalUiEnabled(true);
      expect(await repo.getCrystalUiEnabled(), isTrue);
      await repo.setCrystalUiEnabled(false);
      expect(await repo.getCrystalUiEnabled(), isFalse);
    });

    testWidgets('CrystalUiPreviewCard 与 CrystalAmbientBackground 可正常渲染并响应切换', (
      tester,
    ) async {
      var toggled = false;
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
                    onToggle: () => toggled = true,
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
      expect(toggled, isTrue);
    });

    testWidgets('绯晶发现页组件与四栏底栏正常渲染', (tester) async {
      expect(kCrystalNavTabs.map((t) => t.id).toList(), [
        'discover',
        'favorites',
        'library',
        'user',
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
  });
}
