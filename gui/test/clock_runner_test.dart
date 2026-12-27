import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock/vrc_clock.dart';
import 'package:vrc_clock_gui/src/clock_runner.dart';

ClockRunConfig _config({Duration interval = const Duration(seconds: 1)}) {
  return ClockRunConfig(
    interval: interval,
    timeZone: ClockTimeZone.parse('UTC+8'),
    showDate: true,
    showUtc: true,
    precision: ClockPrecision.second,
    host: '127.0.0.1',
    port: 9000,
  );
}

void main() {
  testWidgets('sends immediately, repeats on the interval, and stops cleanly', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 20, 4, 45, 21);
    final sent = <String>[];
    final runner = ClockRunner(
      now: () => now,
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    runner.start(_config());
    await tester.pump();

    expect(sent, <String>['2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21']);
    expect(runner.isRunning, isTrue);
    expect(runner.sendCount, 1);
    expect(runner.lastError, isNull);
    expect(runner.lastSentAt, now);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(sent, hasLength(2));
    expect(sent.last, '2026-12-20 | UTC 04:45:22 | UTC+8 12:45:22');
    expect(runner.sendCount, 2);

    runner.stop();
    expect(runner.isRunning, isFalse);
    now = now.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(sent, hasLength(2));
  });

  testWidgets('keeps running and retries after a failed send', (tester) async {
    var now = DateTime.utc(2026, 12, 20, 4, 45, 21);
    var attempts = 0;
    final sent = <String>[];
    final runner = ClockRunner(
      now: () => now,
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        attempts++;
        if (attempts == 1) {
          throw SocketException('temporary UDP error');
        }
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    runner.start(_config());
    await tester.pump();

    expect(attempts, 1);
    expect(sent, isEmpty);
    expect(runner.lastError, 'temporary UDP error');
    expect(runner.isRunning, isTrue);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(attempts, 2);
    expect(sent, hasLength(1));
    expect(runner.sendCount, 1);
    expect(runner.lastError, isNull);
    expect(runner.isRunning, isTrue);
    runner.stop();
  });

  testWidgets('sendOnce sends a single message without starting the timer', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 20, 4, 45, 21);
    final sent = <String>[];
    final runner = ClockRunner(
      now: () => now,
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    expect(await runner.sendOnce(_config()), isTrue);
    expect(sent, hasLength(1));
    expect(runner.isRunning, isFalse);
    expect(runner.sendCount, 1);

    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(sent, hasLength(1));
  });
}
