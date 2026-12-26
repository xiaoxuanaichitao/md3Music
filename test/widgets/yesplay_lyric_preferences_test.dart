import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/widgets/apple_lyrics/layout/lyric_preferences.dart';
import 'package:md3music/widgets/md3_lyric_preferences.dart';
import 'package:md3music/widgets/yesplay_lyric_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool get _isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await YesPlayLyricPreferences.instance.reset();
    await YesPlayLyricPreferences.instance.reloadForTest();
  });

  group('YesPlayLyricPreferences 常量、默认值与公式', () {
    test('桌面与移动端常量及当前平台默认值正确', () {
      expect(YesPlayLyricPreferences.minDesktopFontSize, 18.0);
      expect(YesPlayLyricPreferences.maxDesktopFontSize, 72.0);
      expect(YesPlayLyricPreferences.defaultDesktopFontSize, 44.0);

      expect(YesPlayLyricPreferences.minMobileFontSize, 16.0);
      expect(YesPlayLyricPreferences.maxMobileFontSize, 56.0);
      expect(YesPlayLyricPreferences.defaultMobileFontSize, 30.0);

      expect(YesPlayLyricPreferences.minLineSpacing, 0.8);
      expect(YesPlayLyricPreferences.maxLineSpacing, 2.2);
      expect(YesPlayLyricPreferences.defaultLineSpacing, 1.35);

      expect(YesPlayLyricPreferences.minFontWeight, 400);
      expect(YesPlayLyricPreferences.maxFontWeight, 900);
      expect(YesPlayLyricPreferences.defaultFontWeight, 800);

      expect(
        YesPlayLyricPreferences.minFontSizeForCurrentPlatform,
        _isDesktop ? 18.0 : 16.0,
      );
      expect(
        YesPlayLyricPreferences.maxFontSizeForCurrentPlatform,
        _isDesktop ? 72.0 : 56.0,
      );
      expect(
        YesPlayLyricPreferences.defaultFontSizeForCurrentPlatform,
        _isDesktop ? 44.0 : 30.0,
      );

      final prefs = YesPlayLyricPreferences.instance;
      expect(prefs.loaded, isTrue);
      expect(
        prefs.fontSize,
        YesPlayLyricPreferences.defaultFontSizeForCurrentPlatform,
      );
      expect(prefs.lineSpacing, 1.35);
      expect(prefs.fontWeightValue, 800);
      expect(prefs.fontWeight, FontWeight.w800);
      expect(prefs.inactiveFontWeight, FontWeight.w600);
      expect(prefs.alignment, YesPlayLyricAlignment.left);
      expect(prefs.showAuxiliary, isTrue);
      expect(prefs.displayMode, YesPlayLyricDisplayMode.translation);
    });

    test('字号派生公式（active / idle / auxiliary）与字重派生正确', () async {
      final prefs = YesPlayLyricPreferences.instance;

      await prefs.setFontSize(50.0);
      expect(prefs.activeFontSizeFor(wide: true, preview: false), 50.0);
      expect(prefs.activeFontSizeFor(wide: false, preview: false), 50.0);
      // 50 * 0.78 = 39 -> clamp(20, 38) = 38.0
      expect(prefs.activeFontSizeFor(wide: false, preview: true), 38.0);
      // 50 * 0.68 = 34.0
      expect(prefs.idleFontSizeFor(wide: true, preview: false), closeTo(34.0, 1e-6));
      // 38 * 0.72 = 27.36
      expect(
        prefs.idleFontSizeFor(wide: false, preview: true),
        closeTo(27.36, 1e-6),
      );
      // 50 * 0.50 = 25.0
      expect(
        prefs.auxiliaryFontSizeFor(wide: true, preview: false, isActive: true),
        closeTo(25.0, 1e-6),
      );
      // 34 * 0.50 = 17.0
      expect(
        prefs.auxiliaryFontSizeFor(wide: true, preview: false, isActive: false),
        closeTo(17.0, 1e-6),
      );

      // 极小字号下限钳制
      await prefs.setFontSize(YesPlayLyricPreferences.minFontSizeForCurrentPlatform);
      expect(
        prefs.activeFontSizeFor(wide: false, preview: true),
        greaterThanOrEqualTo(20.0),
      );
      expect(
        prefs.idleFontSizeFor(wide: true, preview: false),
        greaterThanOrEqualTo(14.0),
      );
      expect(
        prefs.auxiliaryFontSizeFor(wide: true, preview: false, isActive: false),
        greaterThanOrEqualTo(13.0),
      );

      // 极大字号上限钳制
      await prefs.setFontSize(YesPlayLyricPreferences.maxFontSizeForCurrentPlatform);
      expect(
        prefs.activeFontSizeFor(wide: false, preview: true),
        lessThanOrEqualTo(38.0),
      );
      expect(
        prefs.idleFontSizeFor(wide: true, preview: false),
        lessThanOrEqualTo(52.0),
      );
      expect(
        prefs.auxiliaryFontSizeFor(wide: true, preview: false, isActive: true),
        lessThanOrEqualTo(28.0),
      );

      // 非当前行字重自动细两档且不低于 w300
      await prefs.setFontWeight(400);
      expect(prefs.fontWeight, FontWeight.w400);
      expect(prefs.inactiveFontWeight, FontWeight.w300);

      await prefs.setFontWeight(900);
      expect(prefs.fontWeight, FontWeight.w900);
      expect(prefs.inactiveFontWeight, FontWeight.w700);
    });
  });

  group('边界钳制、持久化、重新加载与重置', () {
    test('setter 越界值会被严格钳制', () async {
      final prefs = YesPlayLyricPreferences.instance;

      await prefs.setFontSize(2.0);
      expect(
        prefs.fontSize,
        YesPlayLyricPreferences.minFontSizeForCurrentPlatform,
      );
      await prefs.setFontSize(999.0);
      expect(
        prefs.fontSize,
        YesPlayLyricPreferences.maxFontSizeForCurrentPlatform,
      );

      await prefs.setLineSpacing(0.1);
      expect(prefs.lineSpacing, YesPlayLyricPreferences.minLineSpacing);
      await prefs.setLineSpacing(9.9);
      expect(prefs.lineSpacing, YesPlayLyricPreferences.maxLineSpacing);

      await prefs.setFontWeight(100);
      expect(prefs.fontWeightValue, YesPlayLyricPreferences.minFontWeight);
      await prefs.setFontWeight(1500);
      expect(prefs.fontWeightValue, YesPlayLyricPreferences.maxFontWeight);
    });

    test('所有配置写入 SharedPreferences 并可通过 reloadForTest 恢复', () async {
      final prefs = YesPlayLyricPreferences.instance;
      var notifications = 0;
      void listener() => notifications++;
      prefs.addListener(listener);
      addTearDown(() => prefs.removeListener(listener));

      await prefs.setFontSize(54.0);
      await prefs.setLineSpacing(1.75);
      await prefs.setFontWeight(900);
      await prefs.setAlignment(YesPlayLyricAlignment.center);
      await prefs.setShowAuxiliary(false);
      await prefs.setDisplayMode(YesPlayLyricDisplayMode.roma);
      expect(notifications, 6);

      // 重复设置同值不重复通知
      await prefs.setFontSize(54.0);
      await prefs.setAlignment(YesPlayLyricAlignment.center);
      expect(notifications, 6);

      final sp = await SharedPreferences.getInstance();
      expect(sp.getDouble('yesplay_lyric_font_size'), 54.0);
      expect(sp.getDouble('yesplay_lyric_line_spacing'), 1.75);
      expect(sp.getInt('yesplay_lyric_font_weight'), 900);
      expect(sp.getString('yesplay_lyric_alignment'), 'center');
      expect(sp.getBool('yesplay_lyric_show_auxiliary'), isFalse);
      expect(sp.getString('yesplay_lyric_display_mode'), 'roma');

      // 修改底层存储后，普通 load() 保持幂等，reloadForTest() 重新加载
      await sp.setDouble('yesplay_lyric_font_size', 36.0);
      await prefs.load();
      expect(prefs.fontSize, 54.0);

      await prefs.reloadForTest();
      expect(prefs.fontSize, 36.0);
      expect(prefs.lineSpacing, 1.75);
      expect(prefs.fontWeightValue, 900);
      expect(prefs.alignment, YesPlayLyricAlignment.center);
      expect(prefs.showAuxiliary, isFalse);
      expect(prefs.displayMode, YesPlayLyricDisplayMode.roma);
    });

    test('持久化脏值在加载时安全钳制/回退默认枚举', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'yesplay_lyric_font_size': 999.0,
        'yesplay_lyric_line_spacing': 0.05,
        'yesplay_lyric_font_weight': 100,
        'yesplay_lyric_alignment': 'unknown_align',
        'yesplay_lyric_display_mode': 'unknown_mode',
      });
      final prefs = YesPlayLyricPreferences.instance;
      await prefs.reloadForTest();

      expect(
        prefs.fontSize,
        YesPlayLyricPreferences.maxFontSizeForCurrentPlatform,
      );
      expect(prefs.lineSpacing, YesPlayLyricPreferences.minLineSpacing);
      expect(prefs.fontWeightValue, YesPlayLyricPreferences.minFontWeight);
      expect(prefs.alignment, YesPlayLyricAlignment.left);
      expect(prefs.displayMode, YesPlayLyricDisplayMode.translation);
    });

    test('reset() 恢复全部默认值并清除 yesplay_lyric_* 键', () async {
      final prefs = YesPlayLyricPreferences.instance;
      await prefs.setFontSize(52.0);
      await prefs.setLineSpacing(1.9);
      await prefs.setFontWeight(600);
      await prefs.setAlignment(YesPlayLyricAlignment.center);
      await prefs.setShowAuxiliary(false);
      await prefs.setDisplayMode(YesPlayLyricDisplayMode.roma);

      await prefs.reset();

      expect(
        prefs.fontSize,
        YesPlayLyricPreferences.defaultFontSizeForCurrentPlatform,
      );
      expect(prefs.lineSpacing, YesPlayLyricPreferences.defaultLineSpacing);
      expect(prefs.fontWeightValue, YesPlayLyricPreferences.defaultFontWeight);
      expect(prefs.alignment, YesPlayLyricAlignment.left);
      expect(prefs.showAuxiliary, isTrue);
      expect(prefs.displayMode, YesPlayLyricDisplayMode.translation);

      final sp = await SharedPreferences.getInstance();
      expect(sp.getDouble('yesplay_lyric_font_size'), isNull);
      expect(sp.getDouble('yesplay_lyric_line_spacing'), isNull);
      expect(sp.getInt('yesplay_lyric_font_weight'), isNull);
      expect(sp.getString('yesplay_lyric_alignment'), isNull);
      expect(sp.getBool('yesplay_lyric_show_auxiliary'), isNull);
      expect(sp.getString('yesplay_lyric_display_mode'), isNull);
    });

    test('不污染 LyricPreferences 与 Md3LyricPreferences 的 key 和状态', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lyric_font_size': 33.0,
        'lyric_line_spacing': 1.1,
        'lyric_font_weight': 700,
        'md3_lyric_font_size': 26.0,
        'md3_lyric_line_spacing': 1.8,
        'md3_lyric_font_weight': 500,
        'md3_lyric_show_auxiliary': false,
        'md3_lyric_display_mode': 'roma',
      });

      await LyricPreferences.instance.setFontSize(33.0);
      await Md3LyricPreferences.instance.setFontSize(26.0);
      await Md3LyricPreferences.instance.setLineSpacing(1.8);
      await Md3LyricPreferences.instance.setFontWeight(500);
      await Md3LyricPreferences.instance.setShowAuxiliary(false);
      await Md3LyricPreferences.instance.setDisplayMode(
        Md3LyricDisplayMode.roma,
      );

      final yesPlay = YesPlayLyricPreferences.instance;
      await yesPlay.reloadForTest();
      await yesPlay.setFontSize(55.0);
      await yesPlay.setLineSpacing(2.0);
      await yesPlay.setFontWeight(900);
      await yesPlay.setAlignment(YesPlayLyricAlignment.center);
      await yesPlay.setShowAuxiliary(false);
      await yesPlay.setDisplayMode(YesPlayLyricDisplayMode.roma);
      await yesPlay.reset();

      final sp = await SharedPreferences.getInstance();
      expect(sp.getDouble('lyric_font_size'), 33.0);
      expect(sp.getDouble('lyric_line_spacing'), 1.1);
      expect(sp.getInt('lyric_font_weight'), 700);
      expect(sp.getDouble('md3_lyric_font_size'), 26.0);
      expect(sp.getDouble('md3_lyric_line_spacing'), 1.8);
      expect(sp.getInt('md3_lyric_font_weight'), 500);
      expect(sp.getBool('md3_lyric_show_auxiliary'), isFalse);
      expect(sp.getString('md3_lyric_display_mode'), 'roma');

      expect(Md3LyricPreferences.instance.fontSize, 26.0);
      expect(Md3LyricPreferences.instance.lineSpacing, 1.8);
      expect(Md3LyricPreferences.instance.fontWeightValue, 500);
      expect(Md3LyricPreferences.instance.showAuxiliary, isFalse);
      expect(
        Md3LyricPreferences.instance.displayMode,
        Md3LyricDisplayMode.roma,
      );
      expect(LyricPreferences.instance.fontSize, 33.0);

      // 清理 AM / MD3 全局单例，避免污染同进程其他测试
      await LyricPreferences.instance.reset();
      await Md3LyricPreferences.instance.reset();
    });
  });
}
