import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/location_runner.dart';
import 'package:vrc_clock_gui/src/location_sampler.dart';

LocationRunConfig _config({Duration interval = const Duration(seconds: 10)}) {
  return LocationRunConfig(
    interval: interval,
    host: '127.0.0.1',
    port: 9000,
    options: const LocationDisplayOptions(),
  );
}

void main() {
  testWidgets('reads asynchronously, repeats, and stops cleanly', (
    tester,
  ) async {
    var sequence = 0;
    final sent = <String>[];
    final runner = LocationRunner(
      messageBuilder: (config) async => 'LOC ${++sequence}',
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    runner.start(_config());
    expect(runner.isRunning, isTrue);
    await tester.pump();
    expect(sent, <String>['LOC 1']);
    expect(runner.sendCount, 1);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(sent, <String>['LOC 1', 'LOC 2']);
    expect(runner.sendCount, 2);

    runner.stop();
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(sent, hasLength(2));
    expect(runner.isRunning, isFalse);
  });

  testWidgets('reports a failed read and keeps retrying', (tester) async {
    var attempts = 0;
    final sent = <String>[];
    final runner = LocationRunner(
      messageBuilder: (config) async {
        attempts++;
        if (attempts == 1) {
          throw const LocationException('Windows 未允许访问位置。');
        }
        return 'Loc 31.2305°N, 121.4737°E (±25m)';
      },
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);

    runner.start(_config());
    await tester.pump();
    expect(runner.lastError, 'Windows 未允许访问位置。');
    expect(runner.isRunning, isTrue);
    expect(sent, isEmpty);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(runner.lastError, isNull);
    expect(sent, <String>['Loc 31.2305°N, 121.4737°E (±25m)']);
    runner.stop();
  });

  testWidgets('sendOnce does not start the timer', (tester) async {
    final sent = <String>[];
    final runner = LocationRunner(
      messageBuilder: (config) async => 'LOC',
      resolveHost: (host) async => InternetAddress.loopbackIPv4,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    addTearDown(runner.dispose);
    expect(await runner.sendOnce(_config()), isTrue);
    expect(sent, <String>['LOC']);
    expect(runner.isRunning, isFalse);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(sent, hasLength(1));
  });
}
