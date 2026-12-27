import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/update_service.dart';

void main() {
  test('compares dotted version numbers correctly', () {
    expect(isVersionNewer('v1.1.0', '1.0.0'), isTrue);
    expect(isVersionNewer('1.10.0', '1.2.0'), isTrue);
    expect(isVersionNewer('v1.0.10', '1.0.9'), isTrue);
    expect(isVersionNewer('v1.0.0', '1.0.0'), isFalse);
    expect(isVersionNewer('1.0.0', 'v1.0.1'), isFalse);
    expect(isVersionNewer('v1.0.0-beta.1', '1.0.0'), isFalse);
  });

  test('reads the latest GitHub release and compares it with this version', () async {
    late Uri requestedUri;
    Map<String, String>? requestedHeaders;
    final service = UpdateService(
      currentVersion: '1.0.0',
      httpRequest: (uri, headers) async {
        requestedUri = uri;
        requestedHeaders = headers;
        return (
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'tag_name': 'v1.1.0',
            'name': 'VRClocus V1.1.0',
            'body': '## 更新内容\n- 新功能',
            'html_url':
                'https://github.com/tomatoOyster/VRClocus/releases/tag/v1.1.0',
            'published_at': '2026-12-27T08:00:00Z',
            'prerelease': false,
            'draft': false,
          }),
        );
      },
    );
    final result = await service.fetchLatestRelease();
    expect(requestedUri.toString(), UpdateService.latestReleaseUri);
    expect(requestedHeaders?['Accept'], 'application/vnd.github+json');
    expect(requestedHeaders?['User-Agent'], contains('VRClocus/1.0.0'));
    expect(result.isNewer, isTrue);
    expect(result.release.tagName, 'v1.1.0');
    expect(result.release.name, 'VRClocus V1.1.0');
    expect(result.release.body, contains('新功能'));
    expect(result.release.htmlUrl, endsWith('/releases/tag/v1.1.0'));
    expect(result.release.publishedAt, isNotNull);
  });

  test('reports when the released version is not newer', () async {
    final service = UpdateService(
      currentVersion: '1.2.0',
      httpRequest: (uri, headers) async => (
        statusCode: 200,
        body: jsonEncode(<String, Object?>{'tag_name': 'v1.1.0'}),
      ),
    );
    final result = await service.fetchLatestRelease();
    expect(result.isNewer, isFalse);
  });

  test('turns GitHub errors into clear update errors', () async {
    Future<UpdateCheckResult> check(int statusCode, String body) {
      return UpdateService(
        httpRequest: (uri, headers) async =>
            (statusCode: statusCode, body: body),
      ).fetchLatestRelease();
    }

    await expectLater(
      check(403, '{}'),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('暂时限制了请求'),
        ),
      ),
    );
    await expectLater(
      check(500, 'error'),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('HTTP 500'),
        ),
      ),
    );
    await expectLater(
      check(200, 'not json'),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('无法解析'),
        ),
      ),
    );
  });
}
