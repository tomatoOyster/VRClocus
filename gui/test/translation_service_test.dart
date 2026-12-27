import 'dart:convert';

import 'package:crypto/crypto.dart' show md5;
import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/translation_service.dart';

void main() {
  group('Google translation', () {
    test('is the default and joins translated response segments', () async {
      late String method;
      late Uri uri;
      final service = TranslationService(
        httpRequest: (requestMethod, requestUri, {headers, body}) async {
          method = requestMethod;
          uri = requestUri;
          return (
            statusCode: 200,
            body: jsonEncode(<Object?>[
              <Object?>[
                <String>['Hello ', '你好'],
                <String>['world', '世界'],
              ],
              null,
              'zh-CN',
            ]),
          );
        },
      );

      final result = await service.translate(
        text: '你好世界',
        config: const TranslationConfig(
          provider: TranslationProvider.google,
          target: TranslationTarget.english,
        ),
      );

      expect(result, 'Hello world');
      expect(method, 'GET');
      expect(uri.host, 'translate.googleapis.com');
      expect(uri.path, '/translate_a/single');
      expect(uri.queryParameters['sl'], 'zh-CN');
      expect(uri.queryParameters['tl'], 'en');
      expect(uri.queryParameters['q'], '你好世界');
    });

    test('uses the correct target code for Japanese and Russian', () async {
      final requestedCodes = <String>[];
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          requestedCodes.add(uri.queryParameters['tl']!);
          return (
            statusCode: 200,
            body: jsonEncode(<Object>[
              <Object>[
                <String>['訳', '翻'],
              ],
            ]),
          );
        },
      );

      for (final target in <TranslationTarget>[
        TranslationTarget.japanese,
        TranslationTarget.russian,
      ]) {
        await service.translate(
          text: '你好',
          config: TranslationConfig(
            provider: TranslationProvider.google,
            target: target,
          ),
        );
      }
      expect(requestedCodes, <String>['ja', 'ru']);
    });
  });

  group('Baidu translation', () {
    test('signs the request and joins result lines', () async {
      late String method;
      late Uri uri;
      String? requestBody;
      final service = TranslationService(
        httpRequest: (requestMethod, requestUri, {headers, body}) async {
          method = requestMethod;
          uri = requestUri;
          requestBody = body;
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'trans_result': <Map<String, String>>[
                <String, String>{'src': '你好', 'dst': 'Hello'},
                <String, String>{'src': '世界', 'dst': 'world'},
              ],
            }),
          );
        },
      );

      final result = await service.translate(
        text: '你好世界',
        config: const TranslationConfig(
          provider: TranslationProvider.baidu,
          target: TranslationTarget.english,
          baiduAppId: 'my-app',
          baiduSecret: 'my-secret',
        ),
      );

      expect(result, 'Hello\nworld');
      expect(method, 'POST');
      expect(uri.host, 'fanyi-api.baidu.com');
      final parameters = Uri.splitQueryString(requestBody!);
      expect(parameters['q'], '你好世界');
      expect(parameters['from'], 'zh');
      expect(parameters['to'], 'en');
      expect(parameters['appid'], 'my-app');
      expect(parameters['salt'], isNotEmpty);
      final expectedSign = md5
          .convert(utf8.encode('my-app你好世界${parameters['salt']}my-secret'))
          .toString();
      expect(parameters['sign'], expectedSign);
    });

    test('maps Japanese to Baidu jp and reports API errors', () async {
      String? requestBody;
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          requestBody = body;
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'error_code': '54001',
              'error_msg': 'Invalid Sign',
            }),
          );
        },
      );

      await expectLater(
        service.translate(
          text: '你好',
          config: const TranslationConfig(
            provider: TranslationProvider.baidu,
            target: TranslationTarget.japanese,
            baiduAppId: 'app',
            baiduSecret: 'secret',
          ),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            contains('54001'),
          ),
        ),
      );
      expect(Uri.splitQueryString(requestBody!)['to'], 'jp');
    });

    test('requires App ID and secret', () async {
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          fail('HTTP should not be called without credentials');
        },
      );
      await expectLater(
        service.translate(
          text: '你好',
          config: const TranslationConfig(provider: TranslationProvider.baidu),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            contains('App ID 和密钥'),
          ),
        ),
      );
    });
  });

  group('AI translation', () {
    test(
      'uses each built-in endpoint and model with an output-only prompt',
      () async {
        for (final provider in <TranslationProvider>[
          TranslationProvider.openai,
          TranslationProvider.deepseek,
          TranslationProvider.minimax,
        ]) {
          late Uri uri;
          Map<String, dynamic>? requestData;
          Map<String, String>? requestHeaders;
          final service = TranslationService(
            httpRequest: (method, requestUri, {headers, body}) async {
              uri = requestUri;
              requestData = jsonDecode(body!) as Map<String, dynamic>;
              requestHeaders = headers;
              return (
                statusCode: 200,
                body: jsonEncode(<String, Object>{
                  'choices': <Object>[
                    <String, Object>{
                      'message': <String, String>{
                        'role': 'assistant',
                        'content': '  Hello  ',
                      },
                    },
                  ],
                }),
              );
            },
          );

          final result = await service.translate(
            text: '你好',
            config: TranslationConfig(
              provider: provider,
              target: TranslationTarget.japanese,
              apiKey: 'test-key',
            ),
          );

          expect(result, 'Hello');
          expect(uri.toString(), provider.defaultApiUrl);
          expect(requestData!['model'], provider.defaultModel);
          expect(requestData!['stream'], isFalse);
          expect(requestHeaders!['Authorization'], 'Bearer test-key');
          final messages = requestData!['messages'] as List;
          expect(messages, hasLength(2));
          expect(messages[0]['role'], 'system');
          expect(messages[0]['content'], contains('日语'));
          expect(messages[0]['content'], contains('只输出翻译后的文本'));
          expect(messages[0]['content'], contains('不要输出解释'));
          expect(messages[1], <String, String>{
            'role': 'user',
            'content': '你好',
          });
        }
      },
    );

    test('allows a custom OpenAI-compatible URL and model', () async {
      late Uri uri;
      Map<String, dynamic>? requestData;
      final service = TranslationService(
        httpRequest: (method, requestUri, {headers, body}) async {
          uri = requestUri;
          requestData = jsonDecode(body!) as Map<String, dynamic>;
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'choices': <Object>[
                <String, Object>{
                  'message': <String, String>{'content': 'Привет'},
                },
              ],
            }),
          );
        },
      );

      final result = await service.translate(
        text: '你好',
        config: const TranslationConfig(
          provider: TranslationProvider.openai,
          target: TranslationTarget.russian,
          apiKey: 'custom-key',
          apiUrl: 'https://example.test/v1/chat/completions',
          model: 'my-model',
        ),
      );

      expect(result, 'Привет');
      expect(uri.host, 'example.test');
      expect(uri.path, '/v1/chat/completions');
      expect(requestData!['model'], 'my-model');
      final systemPrompt =
          (requestData!['messages'] as List).first['content'] as String;
      expect(systemPrompt, contains('俄语'));
    });

    test(
      'uses a custom system prompt and replaces the target placeholder',
      () async {
        Map<String, dynamic>? requestData;
        final service = TranslationService(
          httpRequest: (method, uri, {headers, body}) async {
            requestData = jsonDecode(body!) as Map<String, dynamic>;
            return (
              statusCode: 200,
              body: jsonEncode(<String, Object>{
                'choices': <Object>[
                  <String, Object>{
                    'message': <String, String>{'content': 'こんにちは'},
                  },
                ],
              }),
            );
          },
        );
        final result = await service.translate(
          text: '你好',
          config: const TranslationConfig(
            provider: TranslationProvider.deepseek,
            target: TranslationTarget.japanese,
            apiKey: 'key',
            model: 'deepseek-chat',
            systemPrompt: '自定义指令：翻译成{target}，只输出译文。',
          ),
        );
        expect(result, 'こんにちは');
        expect(
          (requestData!['messages'] as List).first['content'],
          '自定义指令：翻译成日语，只输出译文。',
        );
        expect(
          TranslationService.buildSystemPrompt(TranslationTarget.english, ''),
          TranslationService.systemPromptFor(TranslationTarget.english),
        );
        expect(
          TranslationService.buildSystemPrompt(
            TranslationTarget.english,
            'Keep it short.',
          ),
          'Keep it short.',
        );
      },
    );

    test('requires an API key and valid URL', () async {
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          fail('HTTP should not be called without a key');
        },
      );
      await expectLater(
        service.translate(
          text: '你好',
          config: const TranslationConfig(
            provider: TranslationProvider.deepseek,
          ),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            contains('需要 API Key'),
          ),
        ),
      );
      await expectLater(
        service.translate(
          text: '你好',
          config: const TranslationConfig(
            provider: TranslationProvider.deepseek,
            apiKey: 'key',
            apiUrl: 'not-a-url',
          ),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            contains('API 地址无效'),
          ),
        ),
      );
    });

    test('includes provider HTTP error details', () async {
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          return (
            statusCode: 401,
            body: jsonEncode(<String, Object>{
              'error': <String, String>{'message': 'Invalid API key'},
            }),
          );
        },
      );
      await expectLater(
        service.translate(
          text: '你好',
          config: const TranslationConfig(
            provider: TranslationProvider.openai,
            apiKey: 'wrong',
          ),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            allOf(contains('HTTP 401'), contains('Invalid API key')),
          ),
        ),
      );
    });
  });

  test('rejects empty input before making a request', () async {
    final service = TranslationService(
      httpRequest: (method, uri, {headers, body}) async {
        fail('HTTP should not be called for empty input');
      },
    );
    await expectLater(
      service.translate(
        text: '   ',
        config: const TranslationConfig(provider: TranslationProvider.google),
      ),
      throwsA(isA<TranslationException>()),
    );
  });

  group('model list', () {
    test(
      'derives the /models URL from built-in chat completion URLs',
      () async {
        const expected = <TranslationProvider, String>{
          TranslationProvider.openai: 'https://api.openai.com/v1/models',
          TranslationProvider.deepseek: 'https://api.deepseek.com/models',
          TranslationProvider.minimax: 'https://api.minimaxi.com/v1/models',
        };
        for (final entry in expected.entries) {
          late String method;
          late Uri uri;
          Map<String, String>? capturedHeaders;
          final service = TranslationService(
            httpRequest: (requestMethod, requestUri, {headers, body}) async {
              method = requestMethod;
              uri = requestUri;
              capturedHeaders = headers;
              return (
                statusCode: 200,
                body: jsonEncode(<String, Object>{
                  'data': <Map<String, String>>[
                    <String, String>{'id': 'model-b'},
                    <String, String>{'id': 'model-a'},
                  ],
                }),
              );
            },
          );
          final models = await service.fetchModels(
            TranslationConfig(provider: entry.key, apiKey: 'test-key'),
          );
          expect(method, 'GET');
          expect(uri.toString(), entry.value);
          expect(capturedHeaders?['Authorization'], 'Bearer test-key');
          expect(models, <String>['model-a', 'model-b']);
        }
      },
    );

    test('supports custom URLs and a models array response', () async {
      late Uri uri;
      final service = TranslationService(
        httpRequest: (method, requestUri, {headers, body}) async {
          uri = requestUri;
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'models': <String>['z-model'],
            }),
          );
        },
      );
      final models = await service.fetchModels(
        const TranslationConfig(
          provider: TranslationProvider.other,
          apiKey: 'key',
          apiUrl: 'https://api.example.test/v1/chat/completions',
          model: 'some-model',
        ),
      );
      expect(uri.toString(), 'https://api.example.test/v1/models');
      expect(models, <String>['z-model']);
    });

    test('can fetch models without an API key', () async {
      Map<String, String>? capturedHeaders;
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          capturedHeaders = headers;
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{
              'data': <Map<String, String>>[
                <String, String>{'id': 'free-model'},
              ],
            }),
          );
        },
      );
      final models = await service.fetchModels(
        const TranslationConfig(provider: TranslationProvider.openai),
      );
      expect(models, <String>['free-model']);
      expect(capturedHeaders?.containsKey('Authorization'), isFalse);
    });

    test('rejects empty model lists', () async {
      final service = TranslationService(
        httpRequest: (method, uri, {headers, body}) async {
          return (
            statusCode: 200,
            body: jsonEncode(<String, Object>{'data': <Object>[]}),
          );
        },
      );
      await expectLater(
        service.fetchModels(
          const TranslationConfig(
            provider: TranslationProvider.openai,
            apiKey: 'key',
          ),
        ),
        throwsA(
          isA<TranslationException>().having(
            (error) => error.message,
            'message',
            contains('没有返回可用的模型列表'),
          ),
        ),
      );
    });
  });
}
