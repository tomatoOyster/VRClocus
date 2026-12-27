import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show md5;

enum TranslationProvider { google, baidu, openai, deepseek, minimax, other }

extension TranslationProviderInfo on TranslationProvider {
  String get id => name;

  String get label => switch (this) {
    TranslationProvider.google => 'Google 翻译',
    TranslationProvider.baidu => '百度翻译',
    TranslationProvider.openai => 'OpenAI',
    TranslationProvider.deepseek => 'DeepSeek',
    TranslationProvider.minimax => 'MiniMax',
    TranslationProvider.other => '其他AI',
  };

  bool get isAi => switch (this) {
    TranslationProvider.openai ||
    TranslationProvider.deepseek ||
    TranslationProvider.minimax ||
    TranslationProvider.other => true,
    _ => false,
  };

  String get defaultApiUrl => switch (this) {
    TranslationProvider.openai => 'https://api.openai.com/v1/chat/completions',
    TranslationProvider.deepseek => 'https://api.deepseek.com/chat/completions',
    TranslationProvider.minimax =>
      'https://api.minimaxi.com/v1/chat/completions',
    _ => '',
  };

  String get defaultModel => switch (this) {
    TranslationProvider.openai => 'gpt-4o-mini',
    TranslationProvider.deepseek => 'deepseek-chat',
    TranslationProvider.minimax => 'MiniMax-Text-01',
    _ => '',
  };
}

TranslationProvider translationProviderFromId(String? id) {
  for (final provider in TranslationProvider.values) {
    if (provider.id == id) {
      return provider;
    }
  }
  return TranslationProvider.google;
}

enum TranslationTarget { english, japanese, russian }

extension TranslationTargetInfo on TranslationTarget {
  String get id => name;

  String get label => switch (this) {
    TranslationTarget.english => '英文',
    TranslationTarget.japanese => '日语',
    TranslationTarget.russian => '俄语',
  };

  String get languageName => label;

  String get googleCode => switch (this) {
    TranslationTarget.english => 'en',
    TranslationTarget.japanese => 'ja',
    TranslationTarget.russian => 'ru',
  };

  /// Baidu uses `jp` for Japanese rather than the ISO-style `ja`.
  String get baiduCode => switch (this) {
    TranslationTarget.english => 'en',
    TranslationTarget.japanese => 'jp',
    TranslationTarget.russian => 'ru',
  };
}

TranslationTarget translationTargetFromId(String? id) {
  for (final target in TranslationTarget.values) {
    if (target.id == id) {
      return target;
    }
  }
  return TranslationTarget.english;
}

class TranslationConfig {
  const TranslationConfig({
    required this.provider,
    this.target = TranslationTarget.english,
    this.baiduAppId = '',
    this.baiduSecret = '',
    this.apiKey = '',
    this.apiUrl = '',
    this.model = '',
    this.systemPrompt = '',
  });

  final TranslationProvider provider;
  final TranslationTarget target;
  final String baiduAppId;
  final String baiduSecret;
  final String apiKey;
  final String apiUrl;
  final String model;
  final String systemPrompt;
}

class TranslationException implements Exception {
  const TranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef TranslationHttpResult = ({int statusCode, String body});
typedef TranslationHttpRequest = Future<TranslationHttpResult> Function(
  String method,
  Uri uri, {
  Map<String, String>? headers,
  String? body,
});

class TranslationService {
  TranslationService({TranslationHttpRequest? httpRequest})
    : _httpRequest = httpRequest ?? _defaultHttpRequest;

  final TranslationHttpRequest _httpRequest;

  /// The system prompt is used only by AI providers. It asks the model to
  /// return the translated text alone, without explanations or extra text.
  static const String systemPromptTemplate =
      '你是一名专业翻译。请把用户提供的中文翻译成{target}。'
      '只输出翻译后的文本，不要输出解释、注释、原文、引号、前缀或任何额外内容。'
      '保留原文的换行和标点。即使输入不完全是中文，也只输出翻译结果。';

  static String systemPromptFor(TranslationTarget target) {
    return systemPromptTemplate.replaceAll('{target}', target.languageName);
  }

  static String buildSystemPrompt(TranslationTarget target, String custom) {
    final trimmed = custom.trim();
    if (trimmed.isEmpty) {
      return systemPromptFor(target);
    }
    return trimmed.replaceAll('{target}', target.languageName);
  }

  Future<String> translate({
    required String text,
    required TranslationConfig config,
  }) async {
    final input = text.trim();
    if (input.isEmpty) {
      throw const TranslationException('请输入要翻译的内容。');
    }
    return switch (config.provider) {
      TranslationProvider.google => _translateGoogle(input, config),
      TranslationProvider.baidu => _translateBaidu(input, config),
      _ => _translateAi(input, config),
    };
  }

  /// Fetches the model list exposed by an OpenAI-compatible `/models` API.
  Future<List<String>> fetchModels(TranslationConfig config) async {
    final provider = config.provider;
    final key = config.apiKey.trim();
    final url = config.apiUrl.trim().isEmpty
        ? provider.defaultApiUrl
        : config.apiUrl.trim();
    final apiUri = Uri.tryParse(url);
    if (apiUri == null ||
        !apiUri.hasScheme ||
        (apiUri.scheme != 'http' && apiUri.scheme != 'https') ||
        apiUri.host.isEmpty) {
      throw TranslationException(
        '${provider.label} 的 API 地址无效，请填写完整的 http(s) 地址。',
      );
    }
    final modelsUri = _modelsUriFor(apiUri);
    final headers = <String, String>{'Accept': 'application/json'};
    if (key.isNotEmpty) {
      headers['Authorization'] = 'Bearer $key';
    }
    final response = await _httpRequest('GET', modelsUri, headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TranslationException(
        '获取模型列表失败（HTTP ${response.statusCode}）：'
        '${_extractError(response.body)}',
      );
    }
    try {
      final decoded = jsonDecode(response.body);
      final source = decoded is Map
          ? (decoded['data'] ?? decoded['models'])
          : decoded;
      final ids = <String>{};
      if (source is List) {
        for (final item in source) {
          if (item is String && item.trim().isNotEmpty) {
            ids.add(item.trim());
          } else if (item is Map) {
            for (final field in const <String>['id', 'model', 'name']) {
              final value = item[field];
              if (value is String && value.trim().isNotEmpty) {
                ids.add(value.trim());
                break;
              }
            }
          }
        }
      }
      final models = ids.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      if (models.isNotEmpty) {
        return models;
      }
    } on FormatException {
      // Reported below as an invalid response.
    }
    throw TranslationException('${provider.label} 没有返回可用的模型列表。');
  }

  Future<String> _translateGoogle(String text, TranslationConfig config) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': 'zh-CN',
      'tl': config.target.googleCode,
      'dt': 't',
      'q': text,
    });
    final response = await _httpRequest('GET', uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TranslationException(
        'Google 翻译请求失败（HTTP ${response.statusCode}），请检查网络或切换翻译 API。',
      );
    }
    try {
      final data = jsonDecode(response.body);
      final buffer = StringBuffer();
      if (data is List && data.isNotEmpty && data[0] is List) {
        for (final segment in data[0] as List) {
          if (segment is List && segment.isNotEmpty && segment[0] is String) {
            buffer.write(segment[0] as String);
          }
        }
      }
      final result = buffer.toString().trim();
      if (result.isNotEmpty) {
        return result;
      }
    } on FormatException {
      // Reported below as an invalid response.
    }
    throw const TranslationException('Google 翻译返回了无法识别的数据。');
  }

  Future<String> _translateBaidu(String text, TranslationConfig config) async {
    if (config.baiduAppId.trim().isEmpty || config.baiduSecret.trim().isEmpty) {
      throw const TranslationException('百度翻译需要 App ID 和密钥，请先在翻译设置中填写。');
    }
    final salt = DateTime.now().millisecondsSinceEpoch.toString();
    final sign = md5
        .convert(
          utf8.encode(
            '${config.baiduAppId.trim()}$text$salt'
            '${config.baiduSecret.trim()}',
          ),
        )
        .toString();
    final body = Uri(
      queryParameters: <String, String>{
        'q': text,
        'from': 'zh',
        'to': config.target.baiduCode,
        'appid': config.baiduAppId.trim(),
        'salt': salt,
        'sign': sign,
      },
    ).query;
    final response = await _httpRequest(
      'POST',
      Uri.https('fanyi-api.baidu.com', '/api/trans/vip/translate'),
      headers: <String, String>{
        'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
      },
      body: body,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TranslationException(
        '百度翻译请求失败（HTTP ${response.statusCode}），请检查网络或 API 配置。',
      );
    }
    try {
      final data = jsonDecode(response.body);
      if (data is! Map) {
        throw const TranslationException('百度翻译返回了无法识别的数据。');
      }
      if (data['error_code'] != null) {
        throw TranslationException(
          '百度翻译失败（${data['error_code']}）：${data['error_msg'] ?? '未知错误'}',
        );
      }
      final results = data['trans_result'];
      if (results is List) {
        final lines = <String>[];
        for (final item in results) {
          if (item is Map && item['dst'] is String) {
            lines.add(item['dst'] as String);
          }
        }
        final result = lines.join('\n').trim();
        if (result.isNotEmpty) {
          return result;
        }
      }
    } on FormatException {
      // Reported below as an invalid response.
    }
    throw const TranslationException('百度翻译返回了无法识别的数据。');
  }

  Future<String> _translateAi(String text, TranslationConfig config) async {
    final key = config.apiKey.trim();
    if (key.isEmpty) {
      throw TranslationException(
        '${config.provider.label} 需要 API Key，请先在翻译设置中填写。',
      );
    }
    final model = config.model.trim().isEmpty
        ? config.provider.defaultModel
        : config.model.trim();
    final url = config.apiUrl.trim().isEmpty
        ? config.provider.defaultApiUrl
        : config.apiUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw TranslationException(
        '${config.provider.label} 的 API 地址无效，请填写完整的 http(s) 地址。',
      );
    }
    if (model.isEmpty) {
      throw TranslationException('${config.provider.label} 需要填写模型名称。');
    }
    final payload = jsonEncode(<String, Object>{
      'model': model,
      'messages': <Map<String, String>>[
        <String, String>{
          'role': 'system',
          'content': buildSystemPrompt(config.target, config.systemPrompt),
        },
        <String, String>{'role': 'user', 'content': text},
      ],
      'temperature': 0.2,
      'stream': false,
    });
    final response = await _httpRequest(
      'POST',
      uri,
      headers: <String, String>{
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json; charset=utf-8',
      },
      body: payload,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TranslationException(
        '${config.provider.label} 请求失败（HTTP ${response.statusCode}）：'
        '${_extractError(response.body)}',
      );
    }
    try {
      final data = jsonDecode(response.body);
      if (data is Map) {
        final choices = data['choices'];
        if (choices is List && choices.isNotEmpty) {
          final message = choices.first is Map
              ? (choices.first as Map)['message']
              : null;
          final content = message is Map ? message['content'] : null;
          if (content is String && content.trim().isNotEmpty) {
            return content.trim();
          }
        }
        if (data['reply'] is String &&
            (data['reply'] as String).trim().isNotEmpty) {
          return (data['reply'] as String).trim();
        }
      }
    } on FormatException {
      // Reported below as an invalid response.
    }
    throw TranslationException(
      '${config.provider.label} 返回了无法识别的数据：${_extractError(response.body)}',
    );
  }
}

Uri _modelsUriFor(Uri apiUri) {
  var path = apiUri.path;
  const suffix = '/chat/completions';
  if (path.toLowerCase().endsWith(suffix)) {
    path = path.substring(0, path.length - suffix.length);
  }
  if (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return Uri(
    scheme: apiUri.scheme,
    userInfo: apiUri.userInfo,
    host: apiUri.host,
    port: apiUri.hasPort ? apiUri.port : null,
    path: '$path/models',
  );
}

String _extractError(String body) {
  try {
    final data = jsonDecode(body);
    if (data is Map) {
      final error = data['error'];
      if (error is Map && error['message'] is String) {
        return _shorten(error['message'] as String);
      }
      if (error is String) {
        return _shorten(error);
      }
      if (data['message'] is String) {
        return _shorten(data['message'] as String);
      }
    }
  } on FormatException {
    // Fall through to the response body.
  }
  return _shorten(body);
}

String _shorten(String value) {
  final singleLine = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  return singleLine.length > 180
      ? '${singleLine.substring(0, 180)}...'
      : singleLine;
}

Future<TranslationHttpResult> _defaultHttpRequest(
  String method,
  Uri uri, {
  Map<String, String>? headers,
  String? body,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client
        .openUrl(method, uri)
        .timeout(const Duration(seconds: 15));
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/json, text/plain, */*',
    );
    headers?.forEach(request.headers.set);
    if (body != null) {
      request.add(utf8.encode(body));
    }
    final response = await request.close().timeout(const Duration(seconds: 25));
    final responseBody = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 25));
    return (statusCode: response.statusCode, body: responseBody);
  } on TimeoutException {
    throw const TranslationException('翻译请求超时，请检查网络或 API 地址。');
  } on SocketException catch (error) {
    throw TranslationException('无法连接翻译服务：${error.message}');
  } on HandshakeException catch (error) {
    throw TranslationException('安全连接失败：${error.message}');
  } finally {
    client.close(force: true);
  }
}
