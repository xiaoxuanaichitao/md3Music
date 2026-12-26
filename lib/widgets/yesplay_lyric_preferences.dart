import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// YesPlay 剧场播放页歌词水平对齐方式。
enum YesPlayLyricAlignment { left, center }

/// YesPlay 剧场播放页副行歌词显示模式：翻译或罗马音。
enum YesPlayLyricDisplayMode { translation, roma }

/// YesPlay 剧场播放页的独立歌词显示偏好。
///
/// 使用完全独立的 SharedPreferences key 前缀（`yesplay_lyric_*`），
/// 与 Apple Music（`LyricPreferences`）及 MD3（`Md3LyricPreferences`）互不污染。
class YesPlayLyricPreferences extends ChangeNotifier {
  YesPlayLyricPreferences._();
  static final YesPlayLyricPreferences instance = YesPlayLyricPreferences._();

  // ============== 平台自适应常量与范围 ==============

  static const double minDesktopFontSize = 18.0;
  static const double maxDesktopFontSize = 72.0;
  static const double defaultDesktopFontSize = 44.0;

  static const double minMobileFontSize = 16.0;
  static const double maxMobileFontSize = 56.0;
  static const double defaultMobileFontSize = 30.0;

  static bool get _isDesktopPlatform =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static double get minFontSizeForCurrentPlatform =>
      _isDesktopPlatform ? minDesktopFontSize : minMobileFontSize;

  static double get maxFontSizeForCurrentPlatform =>
      _isDesktopPlatform ? maxDesktopFontSize : maxMobileFontSize;

  static double get defaultFontSizeForCurrentPlatform =>
      _isDesktopPlatform ? defaultDesktopFontSize : defaultMobileFontSize;

  static const double minLineSpacing = 0.8;
  static const double maxLineSpacing = 2.2;
  static const double defaultLineSpacing = 1.35;

  static const int minFontWeight = 400;
  static const int maxFontWeight = 900;
  static const int defaultFontWeight = 800;

  // ============== SharedPreferences keys（完全独立于 AM / MD3） ==============

  static const String _keyFontSize = 'yesplay_lyric_font_size';
  static const String _keyLineSpacing = 'yesplay_lyric_line_spacing';
  static const String _keyFontWeight = 'yesplay_lyric_font_weight';
  static const String _keyAlignment = 'yesplay_lyric_alignment';
  static const String _keyShowAuxiliary = 'yesplay_lyric_show_auxiliary';
  static const String _keyDisplayMode = 'yesplay_lyric_display_mode';

  // ============== 当前状态 ==============

  double _fontSize = defaultFontSizeForCurrentPlatform;
  double _lineSpacing = defaultLineSpacing;
  int _fontWeight = defaultFontWeight;
  YesPlayLyricAlignment _alignment = YesPlayLyricAlignment.left;
  bool _showAuxiliary = true;
  YesPlayLyricDisplayMode _displayMode = YesPlayLyricDisplayMode.translation;
  bool _loaded = false;

  /// 当前主行基准字号，钳位在当前平台有效范围内。
  double get fontSize => _fontSize
      .clamp(minFontSizeForCurrentPlatform, maxFontSizeForCurrentPlatform)
      .toDouble();

  /// 当前激活歌词行字号；移动端收起预览态适当收缩。
  double activeFontSizeFor({required bool wide, required bool preview}) {
    if (!preview) return fontSize;
    return (fontSize * 0.78).clamp(20.0, 38.0).toDouble();
  }

  /// 非激活歌词行字号。
  double idleFontSizeFor({required bool wide, required bool preview}) {
    return (activeFontSizeFor(wide: wide, preview: preview) *
            (preview ? 0.72 : 0.68))
        .clamp(14.0, 52.0)
        .toDouble();
  }

  /// 翻译 / 罗马音副行字号。
  double auxiliaryFontSizeFor({
    required bool wide,
    required bool preview,
    required bool isActive,
  }) {
    final base = isActive
        ? activeFontSizeFor(wide: wide, preview: preview)
        : idleFontSizeFor(wide: wide, preview: preview);
    return (base * 0.50).clamp(13.0, 28.0).toDouble();
  }

  double get lineSpacing => _lineSpacing;

  int get fontWeightValue => _fontWeight;

  FontWeight get fontWeight => FontWeight(_fontWeight);

  FontWeight get inactiveFontWeight =>
      FontWeight((_fontWeight - 200).clamp(300, 900));

  YesPlayLyricAlignment get alignment => _alignment;

  bool get showAuxiliary => _showAuxiliary;

  YesPlayLyricDisplayMode get displayMode => _displayMode;

  bool get loaded => _loaded;

  /// 从 SharedPreferences 加载配置（幂等）。
  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _fontSize =
        (prefs.getDouble(_keyFontSize) ?? defaultFontSizeForCurrentPlatform)
            .clamp(minFontSizeForCurrentPlatform, maxFontSizeForCurrentPlatform)
            .toDouble();
    _lineSpacing = (prefs.getDouble(_keyLineSpacing) ?? defaultLineSpacing)
        .clamp(minLineSpacing, maxLineSpacing)
        .toDouble();
    _fontWeight = (prefs.getInt(_keyFontWeight) ?? defaultFontWeight)
        .clamp(minFontWeight, maxFontWeight);
    _alignment = _alignmentFromName(prefs.getString(_keyAlignment));
    _showAuxiliary = prefs.getBool(_keyShowAuxiliary) ?? true;
    _displayMode = _displayModeFromName(prefs.getString(_keyDisplayMode));
    _loaded = true;
    notifyListeners();
  }

  /// 测试用重新加载：重置 `_loaded` 并重新从 SharedPreferences 读取。
  @visibleForTesting
  Future<void> reloadForTest() async {
    _loaded = false;
    await load();
  }

  Future<void> setFontSize(double size) async {
    final clamped = size
        .clamp(minFontSizeForCurrentPlatform, maxFontSizeForCurrentPlatform)
        .toDouble();
    if (clamped == _fontSize) return;
    _fontSize = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFontSize, _fontSize);
  }

  Future<void> setLineSpacing(double spacing) async {
    final clamped =
        spacing.clamp(minLineSpacing, maxLineSpacing).toDouble();
    if (clamped == _lineSpacing) return;
    _lineSpacing = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyLineSpacing, _lineSpacing);
  }

  Future<void> setFontWeight(int value) async {
    final clamped = value.clamp(minFontWeight, maxFontWeight);
    if (clamped == _fontWeight) return;
    _fontWeight = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyFontWeight, _fontWeight);
  }

  Future<void> setAlignment(YesPlayLyricAlignment alignment) async {
    if (_alignment == alignment) return;
    _alignment = alignment;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAlignment, alignment.name);
  }

  Future<void> setShowAuxiliary(bool enabled) async {
    if (_showAuxiliary == enabled) return;
    _showAuxiliary = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowAuxiliary, enabled);
  }

  Future<void> setDisplayMode(YesPlayLyricDisplayMode mode) async {
    if (_displayMode == mode) return;
    _displayMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDisplayMode, mode.name);
  }

  /// 重置为默认值（不影响 Apple Music / MD3 歌词偏好）。
  Future<void> reset() async {
    _fontSize = defaultFontSizeForCurrentPlatform;
    _lineSpacing = defaultLineSpacing;
    _fontWeight = defaultFontWeight;
    _alignment = YesPlayLyricAlignment.left;
    _showAuxiliary = true;
    _displayMode = YesPlayLyricDisplayMode.translation;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyFontSize);
    await prefs.remove(_keyLineSpacing);
    await prefs.remove(_keyFontWeight);
    await prefs.remove(_keyAlignment);
    await prefs.remove(_keyShowAuxiliary);
    await prefs.remove(_keyDisplayMode);
  }

  static YesPlayLyricAlignment _alignmentFromName(String? name) {
    return name == YesPlayLyricAlignment.center.name
        ? YesPlayLyricAlignment.center
        : YesPlayLyricAlignment.left;
  }

  static YesPlayLyricDisplayMode _displayModeFromName(String? name) {
    return name == YesPlayLyricDisplayMode.roma.name
        ? YesPlayLyricDisplayMode.roma
        : YesPlayLyricDisplayMode.translation;
  }
}
