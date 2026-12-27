import 'dart:io';

import 'clock_message.dart';
import 'osc_message.dart';

/// The OSC address used to put text into VRChat's chatbox.
const String chatboxInputAddress = '/chatbox/input';

/// Maximum chatbox text length documented by VRChat, in Unicode code points.
const int maxChatboxCharacters = 144;

/// Sends OSC chatbox messages to a VRChat client over UDP.
class VrChatChatboxClient {
  VrChatChatboxClient({required this.host, this.port = 9000}) {
    if (port < 1 || port > 65535) {
      throw RangeError.range(port, 1, 65535, 'port');
    }
  }

  final InternetAddress host;
  final int port;

  /// Sends the formatted clock message for [instant] to the chatbox.
  Future<void> sendTimeMessage(DateTime instant) {
    return sendChatboxMessage(formatClockMessage(instant));
  }

  /// Sends [text] immediately, without playing VRChat's notification sound.
  Future<void> sendChatboxMessage(
    String text, {
    bool immediate = true,
    bool playNotificationSound = false,
  }) async {
    if (text.isEmpty) {
      throw ArgumentError.value(text, 'text', 'must not be empty');
    }
    if (text.runes.length > maxChatboxCharacters) {
      throw ArgumentError.value(
        text,
        'text',
        'must be at most $maxChatboxCharacters characters long',
      );
    }

    final datagram = OscMessage(chatboxInputAddress, <Object?>[
      text,
      immediate,
      playNotificationSound,
    ]).encode();

    // Match the sender's address family to the destination. Binding the
    // wildcard address lets the OS choose an available ephemeral port.
    final bindAddress = host.type == InternetAddressType.IPv6
        ? InternetAddress.anyIPv6
        : InternetAddress.anyIPv4;
    final socket = await RawDatagramSocket.bind(bindAddress, 0);
    try {
      final bytesSent = socket.send(datagram, host, port);
      if (bytesSent != datagram.length) {
        throw SocketException(
          'Only $bytesSent of ${datagram.length} OSC bytes were sent.',
        );
      }
    } finally {
      socket.close();
    }
  }
}
