import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:md3music/modules/update/github_release_client.dart';
import 'package:md3music/modules/update/release_info.dart';
import 'package:md3music/modules/update/release_version.dart';
import 'package:md3music/modules/update/update_web_links.dart';

Future<ReleaseInfo?> _fetchRelease(List<String> names) {
  final dio = Dio();
  addTearDown(dio.close);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: {
              'tag_name': 'v6.6.3-b31',
              'assets': [
                for (final name in names)
                  {
                    'name': name,
                    'browser_download_url': 'https://github.com/$name',
                    'size': name.length,
                    'digest': 'sha256:$name',
                  },
              ],
            },
          ),
        );
      },
    ),
  );
  return GithubReleaseClient(dio: dio).fetchLatestDetails();
}

void main() {
  test('带构建后缀的 tag 保留展示文本，安装时比较发布版本', () {
    final info = ReleaseInfo.fromTag(tagName: 'v6.6.3-b31', htmlUrl: '');
    expect(info.tagName, 'v6.6.3-b31');
    expect(info.version, '6.6.3-b31');
    expect(info.normalizedVersion, '6.6.3');
    expect(normalizeReleaseVersion('  V6.6.3+231  '), '6.6.3');
    expect(isSameReleaseVersion(info.tagName, '6.6.3+231'), isTrue);
    expect(isSameReleaseVersion('6.6', '6.6.0'), isTrue);
    expect(isSameReleaseVersion('latest-b31', 'latest'), isTrue);
    expect(isSameReleaseVersion('v', ''), isFalse);
    expect(isSameReleaseVersion('6.6.2', info.version), isFalse);
  });

  test('精确匹配 TaoTone 安装包，顺序不影响选择及对应的元数据', () async {
    const zip = 'TaoTone-Windows-6.6.3.zip';
    const apk = 'TaoTone-6.6.3.apk';
    const names = [
      'Windows-debug.zip',
      'TaoTone-6.6.3-arm64.apk',
      zip,
      apk,
      'md3music-windows-6.6.3.zip',
      'TianLe-6.6.3.apk',
    ];
    for (final order in [names, names.reversed.toList()]) {
      final release = await _fetchRelease(order);
      expect(release?.windowsZipUrl, 'https://github.com/$zip');
      expect(release?.windowsZipSize, zip.length);
      expect(release?.windowsZipDigest, 'sha256:$zip');
      expect(release?.androidApkUrl, 'https://github.com/$apk');
      expect(release?.androidApkSize, apk.length);
    }
  });

  test('无精确新包时按历史名称和平台回退', () async {
    final legacy = await _fetchRelease([
      '桃音电脑版.zip',
      'md3music-windows-6.6.3.zip',
      'app.apk',
      'taotone-arm64.apk',
      'TianLe-6.6.3.apk',
    ]);
    expect(legacy?.windowsZipUrl, endsWith('/md3music-windows-6.6.3.zip'));
    expect(legacy?.androidApkUrl, endsWith('/taotone-arm64.apk'));
    final loose = await _fetchRelease([
      'src.zip',
      '桃音电脑版.zip',
      'app.apk',
      'TianLe.apk',
    ]);
    expect(loose?.windowsZipUrl, endsWith('/桃音电脑版.zip'));
    expect(loose?.androidApkUrl, endsWith('/TianLe.apk'));
    final generic = await _fetchRelease(['src.zip', 'app.apk']);
    expect(generic?.windowsZipUrl, isNull);
    expect(generic?.androidApkUrl, endsWith('/app.apk'));
  });

  test('仓库地址为唯一来源常量', () {
    expect(
      GithubReleaseClient.apiLatestUri.toString(),
      'https://api.github.com/repos/xiaoxuanaichitao/md3Music/releases/latest',
    );
    expect(
      GithubReleaseClient.htmlLatestUri.toString(),
      'https://github.com/xiaoxuanaichitao/md3Music/releases/latest',
    );
    expect(GithubReleaseClient.userAgent, isNotEmpty);
  });

  test('buildMirrorUpdateUrl 为 GitHub 直链附加镜像前缀，非 GitHub 链接原样返回', () {
    expect(
      buildMirrorUpdateUrl(
        'https://github.com/xiaoxuanaichitao/md3Music/releases/download/v6.5.1/TianLe-6.5.1.apk',
      ),
      '${updateGithubMirrorPrefix}https://github.com/xiaoxuanaichitao/md3Music/releases/download/v6.5.1/TianLe-6.5.1.apk',
    );
    expect(
      buildMirrorUpdateUrl('https://example.com/app.apk'),
      'https://example.com/app.apk',
    );
  });

  group('parseTagFromRedirectLocation', () {
    test('标准 Location 解析出 tag', () {
      expect(
        parseTagFromRedirectLocation(
          'https://github.com/zzyoxml/md3Music/releases/tag/v5.6.5',
        ),
        'v5.6.5',
      );
    });

    test('容忍查询串与锚点', () {
      expect(
        parseTagFromRedirectLocation(
          'https://github.com/zzyoxml/md3Music/releases/tag/v5.6.5?x=1',
        ),
        'v5.6.5',
      );
    });

    test('无 tag 段或空值返回 null', () {
      expect(parseTagFromRedirectLocation(null), isNull);
      expect(parseTagFromRedirectLocation(''), isNull);
      expect(
        parseTagFromRedirectLocation(
          'https://github.com/zzyoxml/md3Music/releases',
        ),
        isNull,
      );
      expect(
        parseTagFromRedirectLocation(
          'https://github.com/zzyoxml/md3Music/releases/tag/',
        ),
        isNull,
      );
    });
  });

  group('ReleaseInfo.fromTag', () {
    test('剥离 v 前缀得到展示版本号', () {
      final info = ReleaseInfo.fromTag(
        tagName: 'v5.6.5',
        htmlUrl: 'https://github.com/zzyoxml/md3Music/releases/tag/v5.6.5',
      );
      expect(info.tagName, 'v5.6.5');
      expect(info.version, '5.6.5');
    });

    test('无 v 前缀时原样保留', () {
      final info = ReleaseInfo.fromTag(
        tagName: '5.6.5',
        htmlUrl: 'https://example.com',
      );
      expect(info.version, '5.6.5');
    });
  });
}
