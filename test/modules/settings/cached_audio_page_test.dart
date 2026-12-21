import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:md3music/core/services/audio_micro_cache_service.dart';
import 'package:md3music/data/models/song.dart';
import 'package:md3music/modules/settings/cached_audio_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late AudioMicroCacheService cache;
  const toast = MethodChannel('PonnamKarthik/fluttertoast');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> add(String title, String quality, int size) =>
      cache.onPlaybackSourceStarted(
        Song(
          id: title,
          title: title,
          artist: '歌手$title',
          album: '夏天',
          duration: const Duration(minutes: 3),
          isOnline: true,
        ),
        quality,
        'https://music.invalid/$size.mp3',
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(toast, (_) async => true);
    dir = await Directory.systemTemp.createTemp('taotone_browser_');
    cache = AudioMicroCacheService.forTesting(
      cacheDirProvider: () async => dir,
      isWifiOrEthernetChecker: () async => true,
      downloader: (uri) async {
        final size = int.parse(uri.pathSegments.last.split('.').first);
        return (
          statusCode: 200,
          contentLength: size,
          body: Stream<List<int>>.value(List<int>.filled(size, 1)),
        );
      },
    );
    await cache.init();
    await cache.reconciliation;
    await add('海风', 'flac', 1024);
    await cache.resolveLocalAudioPath('海风', 'flac');
    cache.syncFavoriteSongIds({'海风'});
    await add('山谷', '320', 4096);
    await add('夜雨', '128', 512);
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(toast, null);
    cache.dispose();
    await dir.delete(recursive: true);
  });

  testWidgets('shows metadata, changes order and deletes the selected file', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: CachedAudioPage(service: cache)));
    await tester.pumpAndSettle();

    expect(find.text('已缓存歌曲'), findsOneWidget);
    expect(find.text('共 3 首'), findsOneWidget);
    expect(find.text('已用 5.5 KB / 512 MB'), findsOneWidget);
    expect(find.text('海风'), findsOneWidget);
    expect(find.text('歌手海风'), findsOneWidget);
    expect(find.text('无损 FLAC'), findsOneWidget);
    expect(find.text('1 KB'), findsOneWidget);
    expect(find.text('播放 2 次'), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(find.byTooltip('收藏保护'), findsOneWidget);

    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('夜雨'), lessThan(top('山谷')));
    expect(top('山谷'), lessThan(top('海风')));
    await tester.tap(find.text('常听优先'));
    await tester.pumpAndSettle();
    expect(top('海风'), lessThan(top('夜雨')));
    await tester.tap(find.text('体积最大'));
    await tester.pumpAndSettle();
    expect(top('山谷'), lessThan(top('海风')));
    expect(top('海风'), lessThan(top('夜雨')));

    await tester.tap(find.byTooltip('删除缓存').first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('山谷'), findsNothing);
    expect(find.text('共 2 首'), findsOneWidget);
    expect(find.text('已用 1.5 KB / 512 MB'), findsOneWidget);
    expect(find.byTooltip('删除缓存'), findsNWidgets(2));
    expect(cache.cachedBytes, 1536);
    expect(tester.takeException(), isNull);
  });
}
