import 'dart:convert';
import 'dart:typed_data';

/// A minimal OSC 1.0 message encoder.
///
/// Only string and boolean arguments are supported because those are the
/// argument types required by VRChat's `/chatbox/input` endpoint.
class OscMessage {
  OscMessage(this.address, [Iterable<Object?> arguments = const <Object?>[]])
    : arguments = List<Object?>.unmodifiable(arguments) {
    if (!address.startsWith('/') || address.contains('\u0000')) {
      throw ArgumentError.value(
        address,
        'address',
        'must start with "/" and contain no NUL characters',
      );
    }

    for (final argument in this.arguments) {
      if (argument is! String && argument is! bool) {
        throw ArgumentError.value(
          argument,
          'arguments',
          'only String and bool values are supported',
        );
      }
      if (argument is String && argument.contains('\u0000')) {
        throw ArgumentError.value(
          argument,
          'arguments',
          'string arguments must not contain NUL characters',
        );
      }
    }
  }

  final String address;
  final List<Object?> arguments;

  /// Encodes this message into one OSC packet.
  Uint8List encode() {
    final typeTags = StringBuffer(',');
    final payload = BytesBuilder(copy: false);

    for (final argument in arguments) {
      if (argument is String) {
        typeTags.write('s');
        payload.add(_encodeOscString(argument));
      } else if (argument is bool) {
        typeTags.write(argument ? 'T' : 'F');
      }
    }

    final packet = BytesBuilder(copy: false)
      ..add(_encodeOscString(address))
      ..add(_encodeOscString(typeTags.toString()))
      ..add(payload.takeBytes());
    return packet.takeBytes();
  }
}

Uint8List _encodeOscString(String value) {
  final bytes = utf8.encode(value);
  final byteLength = bytes.length + 1; // Include the NUL terminator.
  final paddedLength = (byteLength + 3) & ~3;
  final result = Uint8List(paddedLength)..setRange(0, bytes.length, bytes);
  return result;
}
