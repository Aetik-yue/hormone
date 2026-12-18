import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hormone/features/update/data/github_release_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _hash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
Map<String, dynamic> _manifest(List<String> abis) => {
  'tag_name': 'v1.3.0',
  'html_url': 'https://github.com/Aetik-yue/hormone/releases/tag/v1.3.0',
  'assets': [
    for (final abi in abis)
      {
        'name': 'hormone-v1.3.0-$abi.apk',
        'browser_download_url':
            'https://github.com/Aetik-yue/hormone/releases/download/v1.3.0/hormone-v1.3.0-$abi.apk',
        'size': 123,
        'digest': 'sha256:$_hash',
      },
  ],
};

void main() {
  test('默认中转 APK，版本和哈希只从 GitHub 获取；可以手动直连', () async {
    final requests = <Uri>[];
    final repository = GitHubReleaseRepository(
      abi: 'arm64-v8a',
      client: MockClient((request) async {
        requests.add(request.url);
        return http.Response(jsonEncode(_manifest(['arm64-v8a'])), 200);
      }),
    );
    addTearDown(repository.close);
    final release = await repository.fetchLatestRelease();
    expect(requests.single.host, 'api.github.com');
    expect(
      release.apkUrl.toString(),
      'https://ghfast.top/https://github.com/Aetik-yue/hormone/releases/download/v1.3.0/hormone-v1.3.0-arm64-v8a.apk',
    );
    expect(release.fallbackUrls.single.host, 'github.com');
    final direct = release.githubOnly!;
    expect(direct.downloadUrls, release.fallbackUrls);
    expect(direct.sha256, _hash);
    expect(direct.apkSize, release.apkSize);
  });

  test('关闭中转后只使用原始下载地址', () async {
    final repository = GitHubReleaseRepository(
      githubProxyUrl: '',
      client: MockClient(
        (_) async => http.Response(jsonEncode(_manifest(['android'])), 200),
      ),
    );
    addTearDown(repository.close);
    final release = await repository.fetchLatestRelease();
    expect(release.downloadUrls, [release.githubOnly!.apkUrl]);
  });

  test('自有镜像优先，然后公共中转，最后 GitHub', () async {
    final repository = GitHubReleaseRepository(
      updateBaseUrl: 'https://updates.example.com/hormone/',
      client: MockClient(
        (_) async => http.Response(jsonEncode(_manifest(['android'])), 200),
      ),
    );
    addTearDown(repository.close);
    expect(
      (await repository.fetchLatestRelease()).downloadUrls.map((u) => u.host),
      ['updates.example.com', 'ghfast.top', 'github.com'],
    );
  });

  test('非本仓库、带凭据或签名参数的地址不发送给第三方', () async {
    for (final url in [
      'https://github.com/other/repo/releases/download/v1/app.apk',
      'https://example.com/app.apk',
      'https://u:p@github.com/Aetik-yue/hormone/releases/download/v1/app.apk',
      'https://github.com/Aetik-yue/hormone/releases/download/v1/app.apk?token=secret',
      'https://github.com:444/Aetik-yue/hormone/releases/download/v1/app.apk',
    ]) {
      final manifest = _manifest(['android']);
      (manifest['assets'] as List).single['browser_download_url'] = url;
      final repository = GitHubReleaseRepository(
        client: MockClient(
          (_) async => http.Response(jsonEncode(manifest), 200),
        ),
      );
      addTearDown(repository.close);
      final release = await repository.fetchLatestRelease();
      expect(release.downloadUrls, [Uri.parse(url)]);
      expect(release.githubOnly, isNull);
    }
  });

  test('拒绝不安全的中转配置', () {
    for (final url in [
      'http://proxy.example/',
      'https://u:p@proxy.example/',
      'https://proxy.example/?token=secret',
      'https://proxy.example/#fragment',
    ]) {
      expect(
        () => GitHubReleaseRepository(githubProxyUrl: url),
        throwsA(isA<UpdateCheckException>()),
      );
    }
  });
  for (final abi in ['arm64-v8a', 'armeabi-v7a', 'x86_64']) {
    test('$abi 选择对应小包，使用内嵌 SHA-256 不再请求校验文件', () async {
      var requests = 0;
      final repository = GitHubReleaseRepository(
        abi: abi,
        client: MockClient((_) async {
          requests++;
          return http.Response(
            jsonEncode(
              _manifest(['android', 'x86_64', 'arm64-v8a', 'armeabi-v7a']),
            ),
            200,
          );
        }),
      );
      addTearDown(repository.close);
      final release = await repository.fetchLatestRelease();
      expect(release.apkFileName, 'hormone-v1.3.0-$abi.apk');
      expect(release.sha256, _hash);
      expect(requests, 1);
    });
  }

  test('缺少对应架构或架构未知时选择通用包', () async {
    for (final abi in ['arm64-v8a', 'unknown']) {
      final repository = GitHubReleaseRepository(
        abi: abi,
        client: MockClient(
          (_) async =>
              http.Response(jsonEncode(_manifest(['x86_64', 'android'])), 200),
        ),
      );
      addTearDown(repository.close);
      expect(
        (await repository.fetchLatestRelease()).apkFileName,
        'hormone-v1.3.0-android.apk',
      );
    }
  });

  test('没有兼容包时不选择其他架构', () async {
    final repository = GitHubReleaseRepository(
      abi: 'arm64-v8a',
      client: MockClient(
        (_) async => http.Response(jsonEncode(_manifest(['x86_64'])), 200),
      ),
    );
    addTearDown(repository.close);
    await expectLater(
      repository.fetchLatestRelease(),
      throwsA(isA<UpdateCheckException>()),
    );
  });

  test('镜像清单只需一次请求，保留同包 GitHub 地址作为备用', () async {
    final requests = <Uri>[];
    final repository = GitHubReleaseRepository(
      abi: 'arm64-v8a',
      updateBaseUrl: 'https://updates.example.com/hormone',
      githubProxyUrl: '',
      client: MockClient((request) async {
        requests.add(request.url);
        return http.Response(
          jsonEncode(_manifest(['arm64-v8a', 'android'])),
          200,
        );
      }),
    );
    addTearDown(repository.close);
    final release = await repository.fetchLatestRelease();
    expect(
      requests.single.toString(),
      'https://updates.example.com/hormone/latest.json',
    );
    expect(
      release.apkUrl.toString(),
      'https://updates.example.com/hormone/v1.3.0/hormone-v1.3.0-arm64-v8a.apk',
    );
    expect(release.fallbackUrls.single.host, 'github.com');
  });

  for (final body in [
    'not json',
    '{}',
    '{"draft":true}',
    '{"prerelease":true}',
  ]) {
    test('镜像无效时回退 GitHub：$body', () async {
      final requests = <Uri>[];
      final repository = GitHubReleaseRepository(
        abi: 'arm64-v8a',
        updateBaseUrl: 'https://updates.example.com/',
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response(
            request.url.host == 'updates.example.com'
                ? body
                : jsonEncode(_manifest(['android'])),
            200,
          );
        }),
      );
      addTearDown(repository.close);
      expect(
        (await repository.fetchLatestRelease()).apkFileName,
        'hormone-v1.3.0-android.apk',
      );
      expect(requests.map((url) => url.host), [
        'updates.example.com',
        'api.github.com',
      ]);
    });
  }
}
