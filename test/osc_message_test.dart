import 'dart:convert';

import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

void main() {
  group('OscMessage', () {
    test('encodes a VRChat chatbox message as an OSC 1.0 packet', () {
      const text = '2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21';
      final encoded = OscMessage('/chatbox/input', <Object?>[
        text,
        true,
        false,
      ]).encode();

      final expected = <int>[
        ...ascii.encode('/chatbox/input'),
        0,
        0,
        ...ascii.encode(',sTF'),
        0,
        0,
        0,
        0,
        ...ascii.encode(text),
        0,
        0,
      ];

      expect(encoded, expected);
      expect(encoded, hasLength(68));
    });

    test('pads strings by their UTF-8 byte length', () {
      final encoded = OscMessage('/test', <Object?>['é']).encode();

      expect(encoded, <int>[
        0x2f,
        0x74,
        0x65,
        0x73,
        0x74,
        0x00,
        0x00,
        0x00,
        0x2c,
        0x73,
        0x00,
        0x00,
        0xc3,
        0xa9,
        0x00,
        0x00,
      ]);
    });

    test('encodes a message with no arguments', () {
      final encoded = OscMessage('/ping').encode();

      expect(encoded, <int>[
        ...ascii.encode('/ping'),
        0,
        0,
        0,
        ...ascii.encode(','),
        0,
        0,
        0,
      ]);
    });

    test('rejects malformed addresses and unsupported arguments', () {
      expect(() => OscMessage(''), throwsArgumentError);
      expect(() => OscMessage('chatbox/input'), throwsArgumentError);
      expect(() => OscMessage('/bad\u0000address'), throwsArgumentError);
      expect(
        () => OscMessage('/chatbox/input', <Object?>[42]),
        throwsArgumentError,
      );
      expect(
        () => OscMessage('/chatbox/input', <Object?>[null]),
        throwsArgumentError,
      );
      expect(
        () => OscMessage('/chatbox/input', <Object?>['bad\u0000text']),
        throwsArgumentError,
      );
    });

    test('defensively copies and exposes an unmodifiable argument list', () {
      final arguments = <Object?>['before', true];
      final message = OscMessage('/test', arguments);

      arguments[0] = 'after';

      expect(message.arguments.first, 'before');
      expect(() => message.arguments.add('extra'), throwsUnsupportedError);
    });
  });
}
