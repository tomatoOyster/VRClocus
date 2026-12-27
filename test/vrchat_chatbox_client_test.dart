import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

void main() {
  group('VrChatChatboxClient', () {
    late RawDatagramSocket server;
    late StreamSubscription<RawSocketEvent> subscription;
    late Completer<Datagram> received;
    late VrChatChatboxClient client;

    setUp(() async {
      server = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      received = Completer<Datagram>();
      subscription = server.listen((event) {
        if (event != RawSocketEvent.read) {
          return;
        }
        final datagram = server.receive();
        if (datagram != null && !received.isCompleted) {
          received.complete(datagram);
        }
      });
      client = VrChatChatboxClient(host: server.address, port: server.port);
    });

    tearDown(() async {
      await subscription.cancel();
      server.close();
    });

    test('sends the formatted time immediately, without sound', () async {
      const text = '2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21';

      await client.sendTimeMessage(DateTime.utc(2026, 12, 20, 4, 45, 21));
      final datagram = await received.future.timeout(
        const Duration(seconds: 2),
      );

      expect(
        datagram.data,
        OscMessage('/chatbox/input', <Object?>[text, true, false]).encode(),
      );
    });

    test('accepts a message at the 144-character limit', () async {
      final text = List<String>.filled(maxChatboxCharacters, 'a').join();

      await client.sendChatboxMessage(text);
      final datagram = await received.future.timeout(
        const Duration(seconds: 2),
      );

      expect(
        datagram.data,
        OscMessage('/chatbox/input', <Object?>[text, true, false]).encode(),
      );
    });

    test('rejects empty and oversized messages without sending', () async {
      await expectLater(client.sendChatboxMessage(''), throwsArgumentError);
      await expectLater(
        client.sendChatboxMessage(
          List<String>.filled(maxChatboxCharacters + 1, 'a').join(),
        ),
        throwsArgumentError,
      );
      await expectLater(
        received.future.timeout(const Duration(milliseconds: 100)),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('rejects ports outside the UDP range', () {
      expect(
        () => VrChatChatboxClient(host: InternetAddress.loopbackIPv4, port: 0),
        throwsRangeError,
      );
      expect(
        () => VrChatChatboxClient(
          host: InternetAddress.loopbackIPv4,
          port: 65536,
        ),
        throwsRangeError,
      );
    });
  });
}
