import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';

import 'clock_message.dart';
import 'clock_time_zone.dart';
import 'refresh_interval.dart';
import 'version.dart';
import 'vrchat_chatbox_client.dart';

const String _defaultHost = '127.0.0.1';
const String _defaultPort = '9000';
const String _defaultInterval = '1s';
const String _defaultTimeZone = 'UTC+8';
const String _defaultPrecision = 'second';
const int _usageExitCode = 64;
const int _failureExitCode = 1;

/// The command-line front end, with injectable clock, transport, output
/// streams, and stop signal so behavior can be tested without VRChat.
class ClockCli {
  ClockCli({
    DateTime Function()? now,
    Future<InternetAddress> Function(String host)? resolveHost,
    Future<void> Function(InternetAddress host, int port, String message)?
    sendMessage,
    StringSink? out,
    StringSink? err,
    this.stopSignal,
  }) : _now = now ?? DateTime.now,
       _resolveHost = resolveHost ?? _defaultResolveHost,
       _sendMessage = sendMessage ?? _defaultSendMessage,
       _out = out ?? stdout,
       _err = err ?? stderr;

  final DateTime Function() _now;
  final Future<InternetAddress> Function(String host) _resolveHost;
  final Future<void> Function(InternetAddress host, int port, String message)
  _sendMessage;
  final StringSink _out;
  final StringSink _err;
  final Future<void>? stopSignal;

  Future<int> run(List<String> arguments) async {
    final parser = _buildParser();
    final ArgResults results;
    try {
      results = parser.parse(arguments);
    } on FormatException catch (error) {
      _err.writeln('参数错误：${error.message}');
      _err.writeln();
      _err.writeln(_usage(parser));
      return _usageExitCode;
    }

    if (results.flag('help')) {
      _out.writeln(_usage(parser));
      return 0;
    }
    if (results.flag('version')) {
      _out.writeln('vrc_clock $packageVersion');
      return 0;
    }
    if (results.rest.isNotEmpty) {
      _err.writeln('参数错误：无法识别的参数：${results.rest.join(' ')}');
      _err.writeln();
      _err.writeln(_usage(parser));
      return _usageExitCode;
    }

    final rawPort = results.option('port')!;
    final port = int.tryParse(rawPort);
    if (port == null || port < 1 || port > 65535) {
      _err.writeln('参数错误：--port 必须是 1 到 65535 之间的整数，收到 "$rawPort"。');
      return _usageExitCode;
    }

    final host = results.option('host')!.trim();
    if (host.isEmpty) {
      _err.writeln('参数错误：--host 不能为空。');
      return _usageExitCode;
    }

    final Duration interval;
    try {
      interval = parseRefreshInterval(results.option('interval')!);
    } on FormatException catch (error) {
      _err.writeln('参数错误：${error.message}');
      return _usageExitCode;
    }

    final ClockTimeZone timeZone;
    try {
      timeZone = ClockTimeZone.parse(results.option('timezone')!);
    } on FormatException catch (error) {
      _err.writeln('参数错误：${error.message}');
      return _usageExitCode;
    }

    final precision = _parsePrecision(results.option('precision')!);
    if (precision == null) {
      _err.writeln('参数错误：--precision 的值无效。');
      return _usageExitCode;
    }

    final showUtc = results.flag('utc');
    final showDate = results.flag('date');
    final once = results.flag('once');
    final dryRun = results.flag('dry-run');

    if (precision == ClockPrecision.date && !showDate) {
      _err.writeln('参数错误：--precision date 只显示日期，不能与 --no-date 同时使用。');
      return _usageExitCode;
    }

    String nextMessage() {
      return formatClockMessage(
        _now(),
        timeZone: timeZone,
        showUtc: showUtc,
        showDate: showDate,
        precision: precision,
      );
    }

    if (dryRun) {
      if (once) {
        _out.writeln('时间消息：${nextMessage()}');
        _out.writeln('未发送（--dry-run）。');
        return 0;
      }

      _out.writeln(
        '开始持续报时：每 ${formatRefreshInterval(interval)} 刷新一次'
        '（--dry-run，不发送），按 Ctrl+C 停止。',
      );
      await _runRepeated(interval, () async {
        _out.writeln('时间消息：${nextMessage()}');
      });
      _out.writeln('已停止。');
      return 0;
    }

    InternetAddress? resolvedAddress;
    var firstSuccessAnnounced = false;
    var lastSendSucceeded = false;

    Future<void> tick() async {
      final message = nextMessage();
      _out.writeln('时间消息：$message');
      try {
        final address = resolvedAddress ?? await _resolveHost(host);
        resolvedAddress = address;
        await _sendMessage(address, port, message);
        lastSendSucceeded = true;
        if (!firstSuccessAnnounced) {
          _out.writeln('已通过 OSC 发送到 ${address.address}:$port。');
          firstSuccessAnnounced = true;
        }
      } on SocketException catch (error) {
        lastSendSucceeded = false;
        _reportSendFailure(error.message, retrying: !once);
      } on ArgumentError catch (error) {
        lastSendSucceeded = false;
        _reportSendFailure(error.message, retrying: !once);
      }
    }

    if (once) {
      await tick();
      return lastSendSucceeded ? 0 : _failureExitCode;
    }

    _out.writeln(
      '开始持续报时：每 ${formatRefreshInterval(interval)} 刷新一次，按 Ctrl+C 停止。',
    );
    await _runRepeated(interval, tick);
    _out.writeln('已停止。');
    return 0;
  }

  void _reportSendFailure(Object? message, {required bool retrying}) {
    final suffix = retrying ? '（下个周期重试）' : '';
    _err.writeln('发送失败：$message$suffix');
  }

  Future<void> _runRepeated(
    Duration interval,
    Future<void> Function() tick,
  ) async {
    var stopped = false;
    Timer? timer;
    Future<void>? inFlight;
    final done = Completer<void>();

    void stop() {
      if (stopped) {
        return;
      }
      stopped = true;
      timer?.cancel();
      if (!done.isCompleted) {
        done.complete();
      }
    }

    final incomingStopSignal = stopSignal ?? _waitForInterrupt();
    unawaited(incomingStopSignal.then((_) => stop()));

    void trigger() {
      if (stopped || inFlight != null) {
        return;
      }
      final future = tick();
      inFlight = future;
      unawaited(
        future.whenComplete(() {
          if (identical(inFlight, future)) {
            inFlight = null;
          }
        }),
      );
    }

    timer = Timer.periodic(interval, (_) => trigger());
    trigger();
    await done.future;

    final pending = inFlight;
    if (pending != null) {
      await pending;
    }
  }
}

Future<int> runCli(List<String> arguments) => ClockCli().run(arguments);

Future<void> _waitForInterrupt() async {
  await ProcessSignal.sigint.watch().first;
}

ArgParser _buildParser() {
  return ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false, help: '显示此帮助信息。')
    ..addFlag('version', negatable: false, help: '显示版本号。')
    ..addOption(
      'interval',
      abbr: 'i',
      defaultsTo: _defaultInterval,
      valueHelp: 'duration',
      help: '刷新间隔：正整数加 s、m 或 h（例如 1s、30s、5m、1h）。',
    )
    ..addOption(
      'timezone',
      defaultsTo: _defaultTimeZone,
      valueHelp: 'zone',
      help: '主时钟时区：IANA 名称（如 Asia/Shanghai）、固定偏移（如 UTC+8、UTC-5:30）或 local。',
    )
    ..addFlag('utc', defaultsTo: true, help: '显示 UTC 时间；使用 --no-utc 隐藏。')
    ..addFlag('date', defaultsTo: true, help: '显示主时钟日期；使用 --no-date 隐藏。')
    ..addOption(
      'precision',
      defaultsTo: _defaultPrecision,
      allowed: const <String>['date', 'hour', 'minute', 'second'],
      valueHelp: 'level',
      help: '时间精度：second、minute、hour；date 表示只显示日期。',
    )
    ..addOption(
      'host',
      defaultsTo: _defaultHost,
      valueHelp: 'address',
      help: 'VRChat 的 OSC 目标地址。',
    )
    ..addOption(
      'port',
      defaultsTo: _defaultPort,
      valueHelp: 'port',
      help: 'VRChat 的 OSC 输入端口。',
    )
    ..addFlag('once', negatable: false, help: '只发送（或打印）一次后退出。')
    ..addFlag('dry-run', negatable: false, help: '只打印消息，不发送 OSC 数据包。');
}

ClockPrecision? _parsePrecision(String value) {
  return switch (value) {
    'date' => ClockPrecision.date,
    'hour' => ClockPrecision.hour,
    'minute' => ClockPrecision.minute,
    'second' => ClockPrecision.second,
    _ => null,
  };
}

String _usage(ArgParser parser) {
  return [
    '用法：vrc_clock [选项]',
    '',
    '读取当前时刻，并通过 OSC 向 VRChat 聊天框发送日期和时间。',
    '默认启动后立即发送一次，随后每 1 秒刷新；按 Ctrl+C 停止。',
    '',
    '选项：',
    parser.usage.trimRight(),
    '',
    '示例：',
    '  vrc_clock',
    '  vrc_clock --interval 5m --timezone Asia/Shanghai',
    '  vrc_clock --no-utc --no-date --precision hour',
    '  vrc_clock --precision date --once --dry-run',
  ].join('\n');
}

Future<InternetAddress> _defaultResolveHost(String host) async {
  final literal = InternetAddress.tryParse(host);
  if (literal != null) {
    return literal;
  }

  final addresses = await InternetAddress.lookup(host);
  if (addresses.isEmpty) {
    throw SocketException('找不到主机 "$host" 对应的地址。');
  }
  for (final address in addresses) {
    if (address.type == InternetAddressType.IPv4) {
      return address;
    }
  }
  return addresses.first;
}

Future<void> _defaultSendMessage(
  InternetAddress host,
  int port,
  String message,
) {
  return VrChatChatboxClient(
    host: host,
    port: port,
  ).sendChatboxMessage(message);
}
