import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'translation_service.dart';

typedef FloatingTranslateCallback = Future<String> Function(
  String text,
  TranslationTarget target,
);
typedef FloatingSendCallback = Future<void> Function(String message);

/// Local loopback bridge between the Flutter settings window and the
/// independent native floating translation card.
class FloatingBridge {
  FloatingBridge({
    required this.translate,
    required this.send,
    this.onTargetChanged,
    this.currentTarget,
    this.executablePath,
  });

  final FloatingTranslateCallback translate;
  final FloatingSendCallback send;
  final ValueChanged<TranslationTarget>? onTargetChanged;
  final TranslationTarget Function()? currentTarget;
  final String? executablePath;

  HttpServer? _server;
  Process? _process;
  String? _token;
  bool _starting = false;

  int? get port => _server?.port;
  String? get token => _token;
  bool get isCardRunning => _process != null;

  /// Starts the local bridge on demand and opens the floating card if it is
  /// not already running. Nothing is launched until the user asks for it.
  Future<void> openCard() async {
    if (_starting) {
      return;
    }
    _starting = true;
    try {
      if (_server == null) {
        _token = _randomToken();
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        _server = server;
        unawaited(_serve(server));
      }
      if (_process == null) {
        await _launch(_server!.port, _token!);
      }
    } on Object {
      // The in-app translation dialog still works if the card cannot start.
    } finally {
      _starting = false;
    }
  }

  String _randomToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _launch(int port, String token) async {
    final file = File(executablePath ?? _defaultExecutablePath());
    if (!await file.exists()) {
      return;
    }
    try {
      final process = await Process.start(file.path, <String>[
        '--port',
        '$port',
        '--token',
        token,
        '--parent',
        '$pid',
      ], workingDirectory: file.parent.path);
      _process = process;
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      unawaited(
        process.exitCode.then((_) {
          if (_process == process) {
            _process = null;
          }
        }),
      );
    } on Object {
      // Keep the bridge server available even if launching the card failed.
    }
  }

  static String _defaultExecutablePath() {
    final directory = File(Platform.resolvedExecutable).parent.path;
    return '$directory${Platform.pathSeparator}VRClocusFloat.exe';
  }

  Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_handle(request));
      }
    } on Object {
      // Server closed.
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'POST') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      if (request.headers.value('x-vrclocus-token') != _token) {
        response.statusCode = HttpStatus.forbidden;
        return;
      }
      final raw = await utf8.decoder.bind(request).join();
      final decoded = raw.isEmpty ? null : jsonDecode(raw);
      final body = decoded is Map
          ? decoded.cast<String, dynamic>()
          : <String, dynamic>{};

      if (request.uri.path == '/translate') {
        final text = body['text'] is String
            ? (body['text'] as String).trim()
            : '';
        if (text.isEmpty) {
          _write(response, <String, Object?>{
            'ok': false,
            'error': '请输入要翻译的内容。',
          });
          return;
        }
        final requestedTarget = body['target'];
        final target = requestedTarget is String
            ? translationTargetFromId(requestedTarget)
            : (currentTarget?.call() ?? TranslationTarget.english);
        final translated = await translate(text, target);
        if (translated.length > 144 || translated.split('\n').length > 9) {
          _write(response, <String, Object?>{
            'ok': false,
            'error': '翻译结果超过 VRChat 限制（最多 144 字符、9 行），请缩短原文后重试。',
          });
          return;
        }
        if (requestedTarget is String) {
          onTargetChanged?.call(target);
        }
        _write(response, <String, Object?>{
          'ok': true,
          'translation': translated,
        });
        return;
      }

      if (request.uri.path == '/send') {
        final text = body['text'] is String
            ? (body['text'] as String).trim()
            : '';
        if (text.isEmpty) {
          _write(response, <String, Object?>{
            'ok': false,
            'error': '没有可发送的翻译结果。',
          });
          return;
        }
        if (text.length > 144 || text.split('\n').length > 9) {
          _write(response, <String, Object?>{
            'ok': false,
            'error': '消息超过 VRChat 限制（最多 144 字符、9 行）。',
          });
          return;
        }
        await send(text);
        _write(response, <String, Object?>{'ok': true});
        return;
      }

      response.statusCode = HttpStatus.notFound;
    } on TranslationException catch (error) {
      _write(response, <String, Object?>{'ok': false, 'error': error.message});
    } on Object catch (error) {
      _write(response, <String, Object?>{
        'ok': false,
        'error': error.toString(),
      });
    } finally {
      try {
        await response.close();
      } on Object {
        // Client already disconnected.
      }
    }
  }

  void _write(HttpResponse response, Map<String, Object?> data) {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(data));
  }

  void stop() {
    _server?.close(force: true);
    _server = null;
    _token = null;
    final process = _process;
    _process = null;
    if (process != null) {
      try {
        process.kill();
      } on Object {
        // Already exited.
      }
    }
  }
}

/// `ValueChanged` without importing Flutter into the bridge module.
typedef ValueChanged<T> = void Function(T value);
