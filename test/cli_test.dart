import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

typedef _SentMessage = ({InternetAddress host, int port, String message});

void main() {
  group('ClockCli', () {
    final fixedInstant = DateTime.utc(2026, 12, 20, 4, 45, 21);
    const expectedMessage = '2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21';

    late StringBuffer out;
    late StringBuffer err;
    late List<_SentMessage> sent;
    late List<String> resolvedHosts;

    setUp(() {
      out = StringBuffer();
      err = StringBuffer();
      sent = <_SentMessage>[];
      resolvedHosts = <String>[];
    });

    ClockCli buildCli({
      DateTime Function()? now,
      Future<InternetAddress> Function(String host)? resolveHost,
      Future<void> Function(InternetAddress host, int port, String message)?
      sendMessage,
      Future<void>? stopSignal,
    }) {
      return ClockCli(
        now: now ?? () => fixedInstant,
        resolveHost:
            resolveHost ??
            (host) async {
              resolvedHosts.add(host);
              return InternetAddress.loopbackIPv4;
            },
        sendMessage:
            sendMessage ??
            (host, port, message) async {
              sent.add((host: host, port: port, message: message));
            },
        out: out,
        err: err,
        stopSignal: stopSignal,
      );
    }

    test('--help documents every option without sending', () async {
      expect(await buildCli().run(['--help']), 0);

      final help = out.toString();
      for (final fragment in <String>[
        '用法：vrc_clock [选项]',
        '-h, --help',
        '-i, --interval=<duration>',
        '--timezone=<zone>',
        '--[no-]utc',
        '--[no-]date',
        '--precision=<level>',
        '--host=<address>',
        '--port=<port>',
        '--once',
        '--dry-run',
      ]) {
        expect(help, contains(fragment), reason: fragment);
      }
      expect(err.toString(), isEmpty);
      expect(sent, isEmpty);
      expect(resolvedHosts, isEmpty);
    });

    test('--version prints the package version', () async {
      expect(await buildCli().run(['--version']), 0);
      expect(out.toString().trim(), 'vrc_clock $packageVersion');
      expect(sent, isEmpty);
    });

    test(
      '--dry-run --once prints one message without touching the network',
      () async {
        expect(await buildCli().run(['--dry-run', '--once']), 0);

        expect(out.toString(), contains('时间消息：$expectedMessage'));
        expect(out.toString(), contains('未发送（--dry-run）。'));
        expect(out.toString(), isNot(contains('开始持续报时')));
        expect(err.toString(), isEmpty);
        expect(sent, isEmpty);
        expect(resolvedHosts, isEmpty);
      },
    );

    test('--once sends once to the default VRChat OSC endpoint', () async {
      expect(await buildCli().run(['--once']), 0);

      expect(resolvedHosts, <String>['127.0.0.1']);
      expect(sent, hasLength(1));
      expect(sent.single.host, InternetAddress.loopbackIPv4);
      expect(sent.single.port, 9000);
      expect(sent.single.message, expectedMessage);
      expect(out.toString(), contains('时间消息：$expectedMessage'));
      expect(out.toString(), contains('已通过 OSC 发送到 127.0.0.1:9000。'));
      expect(out.toString(), isNot(contains('开始持续报时')));
      expect(err.toString(), isEmpty);
    });

    test('--once passes custom host and port through to the sender', () async {
      expect(
        await buildCli().run(<String>[
          '--once',
          '--host',
          'example.test',
          '--port',
          '9100',
        ]),
        0,
      );

      expect(resolvedHosts, <String>['example.test']);
      expect(sent, hasLength(1));
      expect(sent.single.port, 9100);
      expect(sent.single.message, expectedMessage);
    });

    test(
      '--once applies timezone, visibility, and precision options',
      () async {
        expect(
          await buildCli().run(<String>[
            '--once',
            '--timezone',
            'America/New_York',
            '--no-utc',
            '--no-date',
            '--precision',
            'minute',
          ]),
          0,
        );

        expect(sent.single.message, 'America/New_York 23:45');
        expect(out.toString(), contains('时间消息：America/New_York 23:45'));
      },
    );

    test(
      '--once --precision date uses the selected timezone calendar date',
      () async {
        final cli = buildCli(now: () => DateTime.utc(2026, 12, 20, 20, 30, 5));

        expect(
          await cli.run(<String>[
            '--once',
            '--timezone',
            'Asia/Tokyo',
            '--precision',
            'date',
          ]),
          0,
        );

        expect(sent.single.message, '2026-12-21');
        expect(out.toString(), contains('时间消息：2026-12-21'));
      },
    );

    test('rejects invalid ports with exit code 64', () async {
      for (final port in <String>['0', '65536', 'abc']) {
        out.clear();
        err.clear();

        expect(await buildCli().run(<String>['--once', '--port', port]), 64);
        expect(err.toString(), contains('--port'));
      }
      expect(sent, isEmpty);
      expect(resolvedHosts, isEmpty);
    });

    test('rejects an empty host with exit code 64', () async {
      expect(await buildCli().run(<String>['--once', '--host', '  ']), 64);
      expect(err.toString(), contains('--host'));
      expect(sent, isEmpty);
    });

    test('rejects invalid refresh intervals with exit code 64', () async {
      for (final input in <String>['0s', '5', 'abc', '8761h']) {
        out.clear();
        err.clear();

        expect(
          await buildCli().run(<String>['--once', '--interval', input]),
          64,
          reason: input,
        );
        expect(err.toString(), contains('参数错误：'));
        expect(err.toString(), contains('刷新间隔'));
      }
      expect(sent, isEmpty);
      expect(resolvedHosts, isEmpty);
    });

    test('rejects invalid timezones with exit code 64', () async {
      expect(
        await buildCli().run(<String>['--once', '--timezone', 'Mars/Olympus']),
        64,
      );
      expect(err.toString(), contains('未知时区'));
      expect(sent, isEmpty);
      expect(resolvedHosts, isEmpty);
    });

    test('rejects invalid precision values with exit code 64', () async {
      expect(
        await buildCli().run(<String>['--once', '--precision', 'day']),
        64,
      );
      expect(err.toString(), contains('参数错误：'));
      expect(sent, isEmpty);
    });

    test('rejects precision=date together with --no-date', () async {
      expect(
        await buildCli().run(<String>[
          '--once',
          '--precision',
          'date',
          '--no-date',
        ]),
        64,
      );
      expect(err.toString(), contains('--precision date'));
      expect(err.toString(), contains('--no-date'));
      expect(sent, isEmpty);
    });

    test(
      'rejects unknown options and extra arguments with exit code 64',
      () async {
        expect(await buildCli().run(<String>['--unknown']), 64);
        expect(err.toString(), contains('参数错误：'));
        expect(out.toString(), isEmpty);

        out.clear();
        err.clear();

        expect(await buildCli().run(<String>['extra']), 64);
        expect(err.toString(), contains('extra'));
        expect(sent, isEmpty);
      },
    );

    test('--once returns 1 when host resolution fails', () async {
      final failingCli = buildCli(
        resolveHost: (host) async {
          throw SocketException('DNS lookup failed');
        },
      );

      expect(await failingCli.run(['--once']), 1);
      expect(out.toString(), contains('时间消息：$expectedMessage'));
      expect(err.toString(), contains('发送失败：DNS lookup failed'));
      expect(err.toString(), isNot(contains('重试')));
    });

    test('--once returns 1 when sending the OSC packet fails', () async {
      final failingCli = buildCli(
        sendMessage: (host, port, message) async {
          throw SocketException('UDP send failed');
        },
      );

      expect(await failingCli.run(['--once']), 1);
      expect(out.toString(), contains('时间消息：$expectedMessage'));
      expect(err.toString(), contains('发送失败：UDP send failed'));
      expect(err.toString(), isNot(contains('重试')));
    });

    test('defaults to a 1s loop and runs until stopped', () async {
      final stop = Completer<void>();
      final secondSend = Completer<void>();
      var nowCalls = 0;
      final cli = buildCli(
        now: () => fixedInstant.add(Duration(seconds: nowCalls++)),
        sendMessage: (host, port, message) async {
          sent.add((host: host, port: port, message: message));
          if (sent.length == 2 && !secondSend.isCompleted) {
            secondSend.complete();
          }
        },
        stopSignal: stop.future,
      );

      final runFuture = cli.run([]);
      var finished = false;
      final resultFuture = runFuture.then((code) {
        finished = true;
        return code;
      });

      try {
        await secondSend.future.timeout(const Duration(seconds: 3));
        expect(finished, isFalse);
        expect(sent, hasLength(2));
        expect(sent[0].message, expectedMessage);
        expect(sent[1].message, '2026-12-20 | UTC 04:45:22 | UTC+8 12:45:22');
      } finally {
        if (!stop.isCompleted) {
          stop.complete();
        }
      }

      expect(await resultFuture.timeout(const Duration(seconds: 2)), 0);
      expect(finished, isTrue);
      expect(sent, hasLength(2));
      expect(resolvedHosts, <String>['127.0.0.1']);
      expect(out.toString(), contains('开始持续报时：每 1s 刷新一次，按 Ctrl+C 停止。'));
      expect(out.toString(), contains('已通过 OSC 发送到 127.0.0.1:9000。'));
      expect(out.toString(), contains('已停止。'));
      expect(err.toString(), isEmpty);
    });

    test(
      'continuous dry-run repeats the configured display without network',
      () async {
        final stop = Completer<void>();
        final cli = buildCli(stopSignal: stop.future);

        final runFuture = cli.run(<String>[
          '--dry-run',
          '--interval',
          '5m',
          '--timezone',
          'Asia/Shanghai',
          '--no-utc',
          '--no-date',
          '--precision',
          'minute',
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        stop.complete();

        expect(await runFuture.timeout(const Duration(seconds: 2)), 0);
        expect(
          out.toString(),
          contains('开始持续报时：每 5m 刷新一次（--dry-run，不发送），按 Ctrl+C 停止。'),
        );
        expect(out.toString(), contains('时间消息：Asia/Shanghai 12:45'));
        expect(out.toString(), contains('已停止。'));
        expect(sent, isEmpty);
        expect(resolvedHosts, isEmpty);
        expect(err.toString(), isEmpty);
      },
    );

    test('continuous mode retries a failed send on the next tick', () async {
      final stop = Completer<void>();
      final secondAttempt = Completer<void>();
      var attempts = 0;
      final cli = buildCli(
        sendMessage: (host, port, message) async {
          attempts++;
          if (attempts == 1) {
            throw SocketException('temporary UDP error');
          }
          sent.add((host: host, port: port, message: message));
          if (!secondAttempt.isCompleted) {
            secondAttempt.complete();
          }
        },
        stopSignal: stop.future,
      );

      final runFuture = cli.run([]);
      try {
        await secondAttempt.future.timeout(const Duration(seconds: 3));
      } finally {
        if (!stop.isCompleted) {
          stop.complete();
        }
      }

      expect(await runFuture.timeout(const Duration(seconds: 2)), 0);
      expect(attempts, 2);
      expect(sent, hasLength(1));
      expect(err.toString(), contains('发送失败：temporary UDP error（下个周期重试）'));
      expect(out.toString(), contains('已通过 OSC 发送到 127.0.0.1:9000。'));
      expect(out.toString(), contains('已停止。'));
    });
  });
}
