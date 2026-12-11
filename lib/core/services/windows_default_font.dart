import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// Windows 便携包内嵌的现代无衬线中文默认字体（可商用、SIL OFL 1.1）。
///
/// 字体来源：Noto Sans SC / Source Han Sans（Android 默认同源无衬线字族，
/// 与苹果 PingFang SC 同属现代黑体风格），覆盖简体 + 繁体常用字 + 日文汉字假名 +
/// 韩文 Hangul + 完整拉丁字符与音乐符号，按 OFL 条件 3 改名为 **MD3MusicSans**，
/// 随便携包分发，不进入 Flutter assets，因此不会打进 Android APK。
///
/// 内置双字重实例：
/// - `MD3MusicSans.ttf`（Medium 500）：全局 UI 正文、翻译副行与非当前歌词；
/// - `MD3MusicSans-Bold.ttf`（Bold 700）：主歌词与标题，呈现清晰的苹果/安卓粗体观感。
///
/// 同时提供现代无衬线回退链 [fallbackFamilies]，即便遇到生僻字也不会回退到宋体（SimSun）。
class WindowsDefaultFont {
  /// 字体族名（与 .ttf 内部 nameID 1 一致，FontLoader 与 C++ CreateFontW 共用）。
  static const String family = 'MD3MusicSans';

  /// 便携包内常规/中等字重字体文件名（相对 <exe目录>/data/fonts/）。
  static const String fileName = 'MD3MusicSans.ttf';

  /// 便携包内粗体字重字体文件名（相对 <exe目录>/data/fonts/）。
  static const String boldFileName = 'MD3MusicSans-Bold.ttf';

  /// Windows 端现代无衬线字体回退链（绝不回退到锯齿宋体 SimSun）。
  static const List<String> fallbackFamilies = <String>[
    'PingFang SC',
    'SF Pro Display',
    'Noto Sans SC',
    'HarmonyOS Sans SC',
    'MiSans',
    'Microsoft YaHei UI',
    'Segoe UI',
  ];

  /// 仅在 Windows 返回无衬线回退链；其他平台返回 null，保持系统默认行为。
  static List<String>? get activeFontFamilyFallback =>
      Platform.isWindows ? fallbackFamilies : null;

  static String? _loadedFamily;
  static bool _boldLoaded = false;
  static bool _attempted = false;

  static String? get loadedFamily => _loadedFamily;
  static bool get hasBoldWeight => _boldLoaded;

  /// 基础内置字重（Medium 500）。
  static const int bundledFontWeight = 500;

  /// 内置粗体字重（Bold 700）。
  static const int bundledBoldFontWeight = 700;

  /// 按「是否正在使用内置字体」钳制请求字重。
  ///
  /// - 已加载 Bold (700) 时：允许请求到 700（w600/w700 均走真实 Bold 700 字形，
  ///   w800/w900 收敛至真实 700 避免 GDI/Skia 假粗体发糊）；
  /// - 仅加载单档 Medium (500) 时：回落到 500；
  /// - 非 Windows、内置字体未加载或自定义字体原样返回。
  static FontWeight bundledAwareFontWeight(FontWeight requested) {
    if (!Platform.isWindows || _loadedFamily == null) return requested;
    final maxRealWeight = _boldLoaded
        ? bundledBoldFontWeight
        : bundledFontWeight;
    return requested.value > maxRealWeight
        ? FontWeight.values.firstWhere(
            (w) => w.value == maxRealWeight,
            orElse: () => FontWeight.w700,
          )
        : requested;
  }

  /// 常规字体文件的绝对路径（非 Windows 返回 null）。
  static String? get bundledFontPath => _bundledPath(fileName);

  /// 粗体字体文件的绝对路径（非 Windows 返回 null）。
  static String? get bundledBoldFontPath => _bundledPath(boldFileName);

  static String? _bundledPath(String name) {
    if (!Platform.isWindows) return null;
    final directory = File(Platform.resolvedExecutable).parent.path;
    return '$directory${Platform.pathSeparator}data${Platform.pathSeparator}fonts'
        '${Platform.pathSeparator}$name';
  }

  static Future<void> load({String? fontFilePath}) async {
    if (!Platform.isWindows || _attempted) return;
    _attempted = true;
    final regularFile = File(fontFilePath ?? bundledFontPath!);
    try {
      final regularBytes = await regularFile.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(regularBytes)));

      bool boldLoaded = false;
      final boldPath = fontFilePath == null
          ? bundledBoldFontPath
          : '${regularFile.parent.path}${Platform.pathSeparator}$boldFileName';
      if (boldPath != null) {
        final boldFile = File(boldPath);
        if (await boldFile.exists()) {
          final boldBytes = await boldFile.readAsBytes();
          loader.addFont(Future.value(ByteData.sublistView(boldBytes)));
          boldLoaded = true;
        }
      }

      await loader.load();
      _loadedFamily = family;
      _boldLoaded = boldLoaded;
    } catch (error) {
      // 旧便携包缺少字体时保留系统字体，不让应用启动失败。
      debugPrint('[WindowsDefaultFont] 字体未加载: $error');
    }
  }
}
