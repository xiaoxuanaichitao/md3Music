import 'package:dpad/dpad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:md3music/core/build_flags.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/modules/player/secondary_mini_player.dart';
import 'package:md3music/modules/player/widgets/vinyl_turntable.dart';
import 'package:md3music/modules/user/listen_stats_page.dart';
import 'package:md3music/modules/user/local_listen_stats_view.dart';
import 'package:md3music/providers/local_listen_stats_provider.dart';
import 'package:md3music/providers/player_provider.dart';
import 'package:md3music/providers/theme_provider.dart';
import 'package:md3music/widgets/smart_artwork_image.dart';
import 'package:md3music/widgets/taotone_now_hero_card.dart';
import 'package:md3music/widgets/taotone_studio_aura.dart';

const _song = Song(
  id: 'studio',
  title: '落在耳畔的旋律和一段很长很长的现场演出版本名称.flac',
  artist: '一位名字很长很长的歌手与朋友们',
  album: '此刻聆听',
  duration: Duration(minutes: 4),
);

class _Player extends ChangeNotifier implements PlayerProvider {
  _Player(this.currentSong, this._playing);

  @override
  final Song? currentSong;
  bool _playing;

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> resume({bool notifyRoom = true}) async {
    _playing = true;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyLocalStats extends LocalListenStatsProvider {
  @override
  Future<void> load({bool force = false}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('四个时段包含各自的起止小时，深夜跨过午夜', () {
    for (final (hours, title, subtitle) in const [
      ([5, 10], '晨光序曲', '用一首好歌，唤醒清晨的节拍'),
      ([11, 16], '午后慢时光', '阳光与旋律，正好落在耳畔'),
      ([17, 21], '暮色归途', '晚风轻拂，放一首陪你回家的歌'),
      ([22, 23, 0, 4], '深夜星河', '夜色渐浓，耳机里依然灯火温柔'),
    ]) {
      for (final hour in hours) {
        expect(taoToneGreetingForHour(hour), (title, subtitle));
      }
    }
  });

  test('柔光黑胶默认开启，关闭和再次开启均可跨启动恢复', () async {
    Future<ThemeProvider> start() async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      await theme.windowsSettingsReady;
      await Future<void>.delayed(Duration.zero);
      return theme;
    }

    final prefs = await SharedPreferences.getInstance();
    var theme = await start();
    expect(theme.taoToneStudioEnabled, isTrue);
    for (final enabled in [false, true]) {
      await theme.setTaoToneStudioEnabled(enabled);
      expect(theme.taoToneStudioEnabled, enabled);
      expect(prefs.getBool('settings_taotone_studio_enabled'), enabled);
      theme = await start();
      expect(theme.taoToneStudioEnabled, enabled);
    }
  });

  for (final dark in [false, true]) {
    testWidgets('顶光跟随封面色，关闭或启用壁纸后收起（深色 $dark）', (tester) async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: theme,
          child: MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: dark),
              child: const Align(
                alignment: Alignment.topCenter,
                child: TaoToneStudioAura(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final aura = find.byType(TaoToneStudioAura);
      Finder inside(Type type) =>
          find.descendant(of: aura, matching: find.byType(type));
      RadialGradient gradient() {
        final box = tester.widget<DecoratedBox>(inside(DecoratedBox));
        return (box.decoration as BoxDecoration).gradient! as RadialGradient;
      }

      expect(tester.getSize(aura).height, 260);
      expect(inside(IgnorePointer), findsOneWidget);
      expect(inside(AnimatedContainer), dark ? findsNothing : findsOneWidget);
      final alpha = dark ? 0.22 : 0.13;
      final before = theme.effectiveSeedColor.withValues(alpha: alpha);
      expect(gradient().colors.first.toARGB32(), before.toARGB32());
      expect(gradient().colors.first.a, closeTo(alpha, 0.001));
      expect(gradient().colors.last.a, 0);
      const cover = Color(0xFFE85D88);
      theme.setCoverSeedColor(cover);
      await tester.pump();
      if (!dark) {
        await tester.pump(const Duration(milliseconds: 200));
        expect(gradient().colors.first, isNot(before));
        expect(gradient().colors.first, isNot(cover.withValues(alpha: alpha)));
        await tester.pump(const Duration(milliseconds: 450));
      }
      expect(
        gradient().colors.first.toARGB32(),
        cover.withValues(alpha: alpha).toARGB32(),
      );

      Future<void> checkCollapsed() async {
        await tester.pump();
        expect(inside(SizedBox), findsOneWidget);
        expect(tester.getSize(aura), Size.zero);
        expect(inside(IgnorePointer), findsNothing);
      }

      await theme.setTaoToneStudioEnabled(false);
      await checkCollapsed();
      await theme.setTaoToneStudioEnabled(true);
      await tester.pump();
      expect(tester.getSize(aura).height, 260);
      await theme.setUseBackgroundImage(true);
      await checkCollapsed();
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [360.0, 1200.0]) {
    for (final (song, playing, state) in const [
      (null, false, '空闲'),
      (_song, false, '暂停'),
      (_song, true, '播放'),
    ]) {
      testWidgets('$width 宽 · $state 无溢出，可直达本地听歌档案', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final theme = ThemeProvider();
        final player = _Player(song, playing);
        addTearDown(theme.dispose);
        addTearDown(player.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: theme),
              ChangeNotifierProvider<PlayerProvider>.value(value: player),
              ChangeNotifierProvider<LocalListenStatsProvider>(
                create: (_) => _EmptyLocalStats(),
              ),
            ],
            child: MaterialApp(
              theme: width == 360 ? ThemeData.light() : ThemeData.dark(),
              // 模拟主壳已承载播放条，详情页无需再挂载音频控件。
              builder: kTvBuild
                  ? Dpad.wrap(theme: const DpadThemeData())
                  : (_, child) => SecondaryMiniPlayerHost(
                      ownsBottomBar: true,
                      child: child!,
                    ),
              home: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TaoToneNowHeroCard(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('桃音 STUDIO'), findsOneWidget);
        expect(find.text('听歌档案'), findsOneWidget);
        final record = tester.widget<VinylTurntable>(find.byType(VinylTurntable));
        expect(record.size, inInclusiveRange(96, 128));
        expect(record.isPlaying, playing);
        if (song == null) {
          expect(record.onTap, isNull);
          expect(find.byType(SmartArtworkImage), findsNothing);
          await tester.tap(find.text('黑胶风格'));
          await tester.pump();
          expect(theme.playerPageStyle, PlayerPageStyle.vinylStudio);
        } else {
          expect(record.onTap, isNotNull);
          expect(find.byType(SmartArtworkImage), findsOneWidget);
          expect(find.text(song.displayName), findsOneWidget);
          expect(find.text(song.artist), findsOneWidget);
          if (!playing) {
            expect(find.text('上次聆听'), findsOneWidget);
            await tester.tap(find.text('继续播放'));
            await tester.pump();
            expect(player.isPlaying, isTrue);
          }
          expect(find.text('正在播放'), findsOneWidget);
          expect(find.text('进入黑胶播放页'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('听歌档案'));
        // 唱片持续旋转，按转场时长推进帧。
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        final page = tester.widget<ListenStatsPage>(find.byType(ListenStatsPage));
        expect(page.initialSource, ListenStatsSource.local);
        expect(find.byType(LocalListenStatsView), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
