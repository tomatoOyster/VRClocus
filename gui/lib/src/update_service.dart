import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vrc_clock/vrc_clock.dart';

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateInfo {
  const UpdateInfo({
    required this.tagName,
    required this.name,
    required this.body,
    required this.htmlUrl,
    required this.publishedAt,
    required this.prerelease,
    required this.draft,
  });

  final String tagName;
  final String name;
  final String body;
  final String htmlUrl;
  final DateTime? publishedAt;
  final bool prerelease;
  final bool draft;
}

class UpdateCheckResult {
  const UpdateCheckResult({required this.release, required this.isNewer});

  final UpdateInfo release;
  final bool isNewer;
}

typedef UpdateHttpRequest = Future<({int statusCode, String body})> Function(
  Uri uri,
  Map<String, String> headers,
);

class UpdateService {
  UpdateService({UpdateHttpRequest? httpRequest, String? currentVersion})
    : _httpRequest = httpRequest ?? _defaultHttpRequest,
      _currentVersion = currentVersion ?? packageVersion;

  final UpdateHttpRequest _httpRequest;
  final String _currentVersion;

  static const latestReleaseUri =
      'https://api.github.com/repos/tomatoOyster/VRClocus/releases/latest';

  Future<UpdateCheckResult> fetchLatestRelease() async {
    final uri = Uri.parse(latestReleaseUri);
    ({int statusCode, String body}) response;
    try {
      response = await _httpRequest(uri, <String, String>{
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'VRClocus/$_currentVersion',
      }).timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const UpdateException('检查更新超时，请稍后再试。');
    } on SocketException catch (error) {
      throw UpdateException('检查更新失败：无法连接 GitHub（${error.message}）。');
    } on UpdateException {
      rethrow;
    } on Object catch (error) {
      throw UpdateException('检查更新失败：$error');
    }
    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const UpdateException('检查更新失败：GitHub API 暂时限制了请求，请稍后再试。');
    }
    if (response.statusCode != 200) {
      throw UpdateException(
        response.statusCode == 404
            ? '检查更新失败：没有找到可用的 Release（HTTP 404）。'
            : '检查更新失败：GitHub 返回 HTTP ${response.statusCode}。',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const UpdateException('检查更新失败：GitHub 返回的数据无法解析。');
    }
    if (decoded is! Map) {
      throw const UpdateException('检查更新失败：GitHub 返回的数据无法解析。');
    }
    final data = decoded.cast<String, dynamic>();
    final tag = data['tag_name'];
    if (tag is! String || tag.trim().isEmpty) {
      throw const UpdateException('检查更新失败：Release 缺少版本号。');
    }
    final info = UpdateInfo(
      tagName: tag.trim(),
      name: data['name'] is String ? (data['name'] as String).trim() : '',
      body: data['body'] is String ? data['body'] as String : '',
      htmlUrl: data['html_url'] is String
          ? data['html_url'] as String
          : 'https://github.com/tomatoOyster/VRClocus/releases',
      publishedAt: data['published_at'] is String
          ? DateTime.tryParse(data['published_at'] as String)?.toLocal()
          : null,
      prerelease: data['prerelease'] == true,
      draft: data['draft'] == true,
    );
    return UpdateCheckResult(
      release: info,
      isNewer: isVersionNewer(info.tagName, _currentVersion),
    );
  }
}

Future<({int statusCode, String body})> _defaultHttpRequest(
  Uri uri,
  Map<String, String> headers,
) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    headers.forEach(request.headers.set);
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (statusCode: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

bool isVersionNewer(String latestTag, String currentVersion) {
  final latest = _versionParts(latestTag);
  final current = _versionParts(currentVersion);
  final length = latest.length > current.length
      ? latest.length
      : current.length;
  for (var i = 0; i < length; i++) {
    final a = i < latest.length ? latest[i] : 0;
    final b = i < current.length ? current[i] : 0;
    if (a != b) {
      return a > b;
    }
  }
  return false;
}

List<int> _versionParts(String value) {
  var text = value.trim();
  if (text.startsWith('v') || text.startsWith('V')) {
    text = text.substring(1);
  }
  text = text.split('-').first.split('+').first;
  return text.split('.').map((part) => int.tryParse(part) ?? 0).toList();
}
