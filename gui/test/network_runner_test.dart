import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/network_runner.dart';
import 'package:vrc_clock_gui/src/network_sampler.dart';

NetworkRunConfig _config({Duration interval = const Duration(seconds: 2)}) {
  return NetworkRunConfig(
    interval: interval,
    host: '127.0.0.1',
    port: 9000,
    options: const NetworkDisplayOptions(),
  );
}

void main() {
  testWidgets('sends immediately, repeats on the interval, and stops cleanly', (
    tester,
  ) async {
    var sequence = 0;
    final sent = <String>[];
    final runner = NetworkRunner(
      messageBuilder: (config) => 'NET ${++sequence}',
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    runner.start(_config());
    await tester.pump();
    expect(sent, <String>['NET 1']);
    expect(runner.isRunning, isTrue);
    expect(runner.sendCount, 1);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(sent, <String>['NET 1', 'NET 2']);
    expect(runner.sendCount, 2);

    runner.stop();
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(sent, hasLength(2));
    expect(runner.isRunning, isFalse);
  });

  testWidgets('reports an empty message and does not send it', (tester) async {
    var attempts = 0;
    final runner = NetworkRunner(
      messageBuilder: (config) => '',
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        attempts++;
      },
    );
    addTearDown(runner.dispose);

    expect(await runner.sendOnce(_config()), isFalse);
    expect(attempts, 0);
    expect(runner.lastError, '没有可发送的网络状态信息。');
    expect(runner.sendCount, 0);
  });

  testWidgets('keeps running and retries after a failed send', (tester) async {
    var attempts = 0;
    final sent = <String>[];
    final runner = NetworkRunner(
      messageBuilder: (config) => 'NET',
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
    expect(runner.lastError, 'temporary UDP error');
    expect(runner.isRunning, isTrue);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(sent, <String>['NET']);
    expect(runner.lastError, isNull);
    expect(runner.isRunning, isTrue);
    runner.stop();
  });

  testWidgets('sendOnce does not start the repeating timer', (tester) async {
    final sent = <String>[];
    final runner = NetworkRunner(
      messageBuilder: (config) => 'NET',
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    expect(await runner.sendOnce(_config()), isTrue);
    expect(sent, hasLength(1));
    expect(runner.isRunning, isFalse);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(sent, hasLength(1));
  });
}
