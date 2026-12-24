import 'package:md3music/providers/theme_provider.dart';

/// Native navigation tests must select MD3 explicitly, including the first frame.
class NativeLayoutTheme extends ThemeProvider {
  @override
  bool get taoToneStudioEnabled => false;
}
