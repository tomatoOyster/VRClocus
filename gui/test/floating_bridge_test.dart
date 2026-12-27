import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/floating_bridge.dart';
import 'package:vrc_clock_gui/src/translation_service.dart';

Future<(int, Map<String, dynamic>)> _post(
  int port,
  String path,
  Map<String, Object?> payload, {
  String? token,
}) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    if (token != null) {
      request.headers.set('x-vrclocus-token', token);
    }
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(payload));
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (
      response.statusCode,
      body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(body) as Map<String, dynamic>,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('local bridge translates, sends, and checks its token', () async {
    final sent = <String>[];
    TranslationTarget? changedTarget;
    TranslationTarget? requestedTarget;
    final bridge = FloatingBridge(
      translate: (text, target) async {
        requestedTarget = target;
        return 'Hello $text';
      },
      send: (message) async {
        sent.add(message);
      },
      onTargetChanged: (target) => changedTarget = target,
      currentTarget: () => TranslationTarget.russian,
      executablePath: r'Z:\no-such-folder\VRClocusFloat.exe',
    );
    addTearDown(bridge.stop);
    expect(bridge.port, isNull);
    expect(bridge.isCardRunning, isFalse);
    await bridge.openCard();
    expect(bridge.port, isNotNull);
    expect(bridge.token, isNotNull);
    final port = bridge.port!;
    final token = bridge.token!;

    final unauthorized = await _post(port, '/translate', <String, Object?>{
      'text': '你好',
      'target': 'english',
    });
    expect(unauthorized.$1, 403);

    final translated = await _post(port, '/translate', <String, Object?>{
      'text': '你好',
      'target': 'japanese',
    }, token: token);
    expect(translated.$1, 200);
    expect(translated.$2['ok'], isTrue);
    expect(translated.$2['translation'], 'Hello 你好');
    expect(changedTarget, TranslationTarget.japanese);

    final withoutTarget = await _post(port, '/translate', <String, Object?>{
      'text': '再试一次',
    }, token: token);
    expect(withoutTarget.$2['ok'], isTrue);
    expect(requestedTarget, TranslationTarget.russian);
    expect(changedTarget, TranslationTarget.japanese);

    final sendResult = await _post(port, '/send', <String, Object?>{
      'text': 'Hello 你好',
    }, token: token);
    expect(sendResult.$2['ok'], isTrue);
    expect(sent, <String>['Hello 你好']);

    final tooLong = await _post(port, '/send', <String, Object?>{
      'text': 'x' * 145,
    }, token: token);
    expect(tooLong.$2['ok'], isFalse);
    expect(tooLong.$2['error'].toString(), contains('144'));
    expect(sent, hasLength(1));

    final unknown = await _post(
      port,
      '/unknown',
      <String, Object?>{},
      token: token,
    );
    expect(unknown.$1, 404);
  });
}
