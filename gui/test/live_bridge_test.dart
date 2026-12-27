import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/live_bridge.dart';

Uint8List _packet(int operation, List<int> body, {int version = 1}) {
  final header = ByteData(16);
  header.setUint32(0, 16 + body.length, Endian.big);
  header.setUint16(4, 16, Endian.big);
  header.setUint16(6, version, Endian.big);
  header.setUint32(8, operation, Endian.big);
  header.setUint32(12, 1, Endian.big);
  final builder = BytesBuilder()
    ..add(header.buffer.asUint8List())
    ..add(body);
  return builder.toBytes();
}

Uint8List _zlibPacket(Map<String, dynamic> message) => _packet(
  5,
  zlib.encode(_packet(5, utf8.encode(jsonEncode(message)))),
  version: 2,
);

void _writeVarint(BytesBuilder out, int value) {
  while (value >= 0x80) {
    out.addByte((value & 0x7f) | 0x80);
    value >>= 7;
  }
  out.addByte(value);
}

Uint8List _field(int number, int wireType) {
  final builder = BytesBuilder();
  _writeVarint(builder, (number << 3) | wireType);
  return builder.toBytes();
}

String _interactPb({
  required int uid,
  required String uname,
  required int msgType,
}) {
  final bytes = BytesBuilder();
  bytes.add(_field(1, 0));
  _writeVarint(bytes, uid);
  final name = utf8.encode(uname);
  bytes.add(_field(2, 2));
  _writeVarint(bytes, name.length);
  bytes.add(name);
  bytes.add(_field(5, 0));
  _writeVarint(bytes, msgType);
  // Unknown length-delimited field 9 (fan medal bytes), which must be skipped.
  bytes.add(_field(9, 2));
  _writeVarint(bytes, 3);
  bytes.add(<int>[1, 2, 3]);
  return base64.encode(bytes.toBytes()).replaceAll('=', '');
}

Map<String, dynamic> _danmaku({String text = '你好', String user = '测试观众'}) =>
    <String, dynamic>{
      'cmd': 'DANMU_MSG:4:0:2:2:2:0',
      'info': <Object?>[
        <Object?>[0, 4, 25],
        text,
        <Object?>[10001, user, 0],
      ],
    };

void main() {
  test('normalizes Bilibili room numbers and links', () {
    expect(normalizeLiveRoomId('21452505'), '21452505');
    expect(normalizeLiveRoomId('https://live.bilibili.com/5440?x=1'), '5440');
    expect(normalizeLiveRoomId('live/31028356'), '31028356');
    expect(() => normalizeLiveRoomId(''), throwsA(isA<LiveClientException>()));
    expect(
      () => normalizeLiveRoomId('abc'),
      throwsA(isA<LiveClientException>()),
    );
  });

  test('Bilibili WBI signing mixes keys and includes a sorted w_rid', () {
    final img = 'abcdefghijklmnopqrstuvwxyz012345';
    final sub = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ012345';
    final mixin = BilibiliSigner.mixinKey(img, sub);
    expect(mixin, hasLength(32));
    final query = BilibiliSigner.signedQuery(
      <String, String>{'type': '0', 'id': '5440'},
      mixin,
      timestamp: 1700000000,
    );
    expect(query, startsWith('id=5440&type=0&wts=1700000000&w_rid='));
    expect(
      query,
      hasLength('id=5440&type=0&wts=1700000000&w_rid='.length + 32),
    );
  });

  test('anonymous WS auth carries buvid for rooms that hide danmaku', () {
    final payload = buildBilibiliAuthPayload(
      roomId: 1887757077,
      token: 'token',
      buvid3: 'BUVID3-VALUE',
    );
    expect(payload['uid'], 0);
    expect(payload['buvid'], 'BUVID3-VALUE');
    expect(payload['roomid'], 1887757077);
    expect(payload['protover'], 2);
  });

  test('decodes zlib-wrapped and plain live packets', () {
    final plain = _packet(5, utf8.encode(jsonEncode(_danmaku())));
    final zipped = _zlibPacket(_danmaku(text: '压缩弹幕'));
    final auth = _packet(8, utf8.encode('{"code":0}'));
    final decoded = BilibiliProtocol.decode(
      Uint8List.fromList(<int>[...plain, ...zipped, ...auth]),
    );
    expect(decoded.where((p) => p.operation == 5), hasLength(2));
    expect(decoded.first.json?['cmd'], startsWith('DANMU_MSG'));
    expect(decoded[1].json?['info'][1], '压缩弹幕');
    expect(decoded.last.operation, 8);
    expect(decoded.last.json?['code'], 0);
  });

  test('decodes INTERACT_WORD_V2 protobuf and unknown fields', () {
    final enter = parseLiveEvent(<String, dynamic>{
      'cmd': 'INTERACT_WORD_V2',
      'data': <String, dynamic>{
        'pb': _interactPb(uid: 123456, uname: '测试观众', msgType: 1),
      },
    });
    expect(enter!.kind, LiveEventKind.enter);
    expect(enter.uid, 123456);
    expect(enter.userName, '测试观众');
    expect(enter.action, '进入直播间');
    final follow = parseLiveEvent(<String, dynamic>{
      'cmd': 'INTERACT_WORD_V2',
      'data': <String, dynamic>{
        'pb': _interactPb(uid: 7, uname: '粉丝', msgType: 2),
      },
    });
    expect(follow!.kind, LiveEventKind.follow);
  });

  test('parses danmaku, gift, guard and super chat events', () {
    final danmaku = parseLiveEvent(_danmaku());
    expect(danmaku!.kind, LiveEventKind.danmaku);
    expect(danmaku.userName, '测试观众');
    expect(danmaku.text, '你好');

    final gift = parseLiveEvent(<String, dynamic>{
      'cmd': 'SEND_GIFT',
      'data': <String, dynamic>{
        'uid': 8,
        'uname': '送礼观众',
        'giftName': '小心心',
        'num': 3,
        'price': 1,
      },
    });
    expect(gift!.kind, LiveEventKind.gift);
    expect(gift.giftName, '小心心');
    expect(gift.count, 3);

    final guard = parseLiveEvent(<String, dynamic>{
      'cmd': 'GUARD_BUY',
      'data': <String, dynamic>{
        'uid': 9,
        'username': '舰长观众',
        'guard_level': 2,
        'num': 1,
      },
    });
    expect(guard!.kind, LiveEventKind.guard);
    expect(guard.giftName, '提督');

    final superChat = parseLiveEvent(<String, dynamic>{
      'cmd': 'SUPER_CHAT_MESSAGE',
      'data': <String, dynamic>{
        'uid': 10,
        'message': '加油！',
        'price': 30,
        'user_info': <String, dynamic>{'uname': '留言观众'},
      },
    });
    expect(superChat!.kind, LiveEventKind.superChat);
    expect(superChat.userName, '留言观众');
    expect(superChat.price, 30);
  });

  test('renders templates, translation override, and limits', () {
    final event = parseLiveEvent(_danmaku(text: '  你好\n世界  '))!;
    final rendered = renderLiveMessage(
      event,
      templates: const LiveTemplates(
        danmaku: '{user}: {text} ({original})',
        gift: '礼物 {user} {gift} {count}',
        superChat: 'SC {user} {text} {price}',
        welcome: '{user} {action}',
      ),
      translatedText: 'Hello world',
    );
    expect(rendered, '测试观众: Hello world (你好 世界)');
    final gift = parseLiveEvent(<String, dynamic>{
      'cmd': 'SEND_GIFT',
      'data': <String, dynamic>{
        'uid': 8,
        'uname': 'A',
        'giftName': 'B',
        'num': 2,
      },
    })!;
    expect(
      renderLiveMessage(
        gift,
        templates: const LiveTemplates(gift: '礼物 {user} {gift} {count}'),
      ),
      '礼物 A B 2',
    );
    expect(cleanLiveText(' a\n\n b\t c '), 'a b c');
    expect(
      clipLiveMessage(List.filled(200, 'a').join()),
      '${List.filled(143, 'a').join()}…',
    );
    expect(clipLiveMessage('a\nb\nc\nd\ne\nf\ng\nh\ni\nj'), hasLength(17));
    expect(
      clipLiveMessage('a\nb\nc\nd\ne\nf\ng\nh\ni\nj').split('\n'),
      hasLength(9),
    );
  });
}
