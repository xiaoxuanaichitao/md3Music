import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/modules/player/full_player.dart';
import 'package:md3music/modules/player/full_player_am.dart';
import 'package:md3music/modules/player/full_player_route.dart';
import 'package:md3music/modules/player/full_player_vinyl.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (legacy, expected) in <(bool?, PlayerPageStyle)>[
    (null, PlayerPageStyle.appleMusic),
    (true, PlayerPageStyle.appleMusic),
    (false, PlayerPageStyle.md3),
  ]) {
    test('没有新版样式时，旧开关 $legacy 恢复为 ${expected.name}', () async {
      SharedPreferences.setMockInitialValues({
        if (legacy != null) 'use_am_style_player': legacy,
      });
      final theme = ThemeProvider();
      await theme.amStylePlayerReady;
      expect(theme.playerPageStyle, expected);
      expect(theme.useAmStylePlayer, expected == PlayerPageStyle.appleMusic);
    });
  }

  test('启动偏好尚未读完时仍以主动选择为准', () async {
    SharedPreferences.setMockInitialValues({'player_page_style': 'md3'});
    final theme = ThemeProvider();
    await theme.setPlayerPageStyle(PlayerPageStyle.vinylStudio);
    await theme.amStylePlayerReady;
    expect(theme.playerPageStyle, PlayerPageStyle.vinylStudio);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('player_page_style'), 'vinylStudio');
    expect(prefs.getBool('use_am_style_player'), isFalse);
  });

  test('黑胶样式双写、重启恢复，新键优先于旧开关', () async {
    SharedPreferences.setMockInitialValues({'use_am_style_player': false});
    final theme = ThemeProvider();
    await theme.amStylePlayerReady;
    await theme.setPlayerPageStyle(PlayerPageStyle.vinylStudio);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('player_page_style'), 'vinylStudio');
    expect(prefs.getBool('use_am_style_player'), isFalse);
    expect(theme.useAmStylePlayer, isFalse);
    final restored = ThemeProvider();
    await restored.amStylePlayerReady;
    expect(restored.playerPageStyle, PlayerPageStyle.vinylStudio);

    await prefs.setBool('use_am_style_player', true);
    final conflict = ThemeProvider();
    await conflict.amStylePlayerReady;
    expect(conflict.playerPageStyle, PlayerPageStyle.vinylStudio);
    expect(conflict.useAmStylePlayer, isFalse);
    await conflict.setUseAmStylePlayer(false);
    expect(conflict.playerPageStyle, PlayerPageStyle.md3);
    expect(prefs.getString('player_page_style'), 'md3');
    expect(prefs.getBool('use_am_style_player'), isFalse);
    await conflict.setUseAmStylePlayer(true);
    expect(conflict.playerPageStyle, PlayerPageStyle.appleMusic);
    expect(prefs.getString('player_page_style'), 'appleMusic');
    expect(prefs.getBool('use_am_style_player'), isTrue);
  });

  testWidgets('播放页路由跟随已加载并即时更新的播放器样式', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'use_am_style_player': true});
    final theme = ThemeProvider();
    await theme.amStylePlayerReady;
    expect(theme.useAmStylePlayer, isTrue);

    late BuildContext context;
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final route = fullPlayerRoute(context);
    final consumer = route.builder(context) as Consumer<ThemeProvider>;
    expect(consumer.builder(context, theme, null), isA<AmStyleFullPlayer>());

    await theme.setPlayerPageStyle(PlayerPageStyle.vinylStudio);
    expect(consumer.builder(context, theme, null), isA<VinylStudioFullPlayer>());
    final dock = buildStyledFullPlayer(dockMode: true) as Consumer<ThemeProvider>;
    final page = dock.builder(context, theme, null) as VinylStudioFullPlayer;
    expect(page.dockMode, isTrue);

    await theme.setUseAmStylePlayer(false);
    expect(consumer.builder(context, theme, null), isA<FullPlayer>());

    await theme.setUseAmStylePlayer(true);
    expect(consumer.builder(context, theme, null), isA<AmStyleFullPlayer>());
  });
}
