import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const int kLiveChatboxMaxChars = 144;
const int kLiveChatboxMaxLines = 9;

const String kDefaultLiveDanmakuTemplate = '[{user}] {text}';
const String kDefaultLiveGiftTemplate = '🎁 {user} 送出 {gift} ×{count}';
const String kDefaultLiveSuperChatTemplate = '💬 {user}：{text}';
const String kDefaultLiveWelcomeTemplate = '欢迎 {user} {action}';

const String _liveUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0 Safari/537.36';

enum LiveEventKind { danmaku, gift, guard, superChat, enter, follow, share }

extension LiveEventKindLabel on LiveEventKind {
  String get label => switch (this) {
    LiveEventKind.danmaku => '弹幕',
    LiveEventKind.gift => '礼物',
    LiveEventKind.guard => '舰长',
    LiveEventKind.superChat => '醒目留言',
    LiveEventKind.enter => '进场',
    LiveEventKind.follow => '关注',
    LiveEventKind.share => '分享',
  };
}

class LiveIncomingEvent {
  const LiveIncomingEvent({
    required this.kind,
    required this.uid,
    required this.userName,
    this.text = '',
    this.giftName = '',
    this.count = 1,
    this.price,
    this.action = '',
  });

  final LiveEventKind kind;
  final int uid;
  final String userName;
  final String text;
  final String giftName;
  final int count;
  final num? price;
  final String action;
}

class LiveRoomInfo {
  const LiveRoomInfo({
    required this.roomId,
    required this.title,
    required this.uname,
    required this.liveStatus,
    required this.online,
  });

  final int roomId;
  final String title;
  final String? uname;
  final int liveStatus;
  final int online;

  bool get isLive => liveStatus == 1;
}

class LiveTemplates {
  const LiveTemplates({
    this.danmaku = kDefaultLiveDanmakuTemplate,
    this.gift = kDefaultLiveGiftTemplate,
    this.superChat = kDefaultLiveSuperChatTemplate,
    this.welcome = kDefaultLiveWelcomeTemplate,
  });

  final String danmaku;
  final String gift;
  final String superChat;
  final String welcome;
}

enum LiveClientPhase {
  disconnected,
  connecting,
  connected,
  reconnecting,
  failed,
}

class LiveClientStatus {
  const LiveClientStatus(this.phase, this.message);
  final LiveClientPhase phase;
  final String message;
}

class LiveClientException implements Exception {
  const LiveClientException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Bilibili web WBI query signing (the same public algorithm used by the web player).
class BilibiliSigner {
  static const List<int> mixinKeyEncTab = <int>[
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
    37,
    48,
    7,
    16,
    24,
    55,
    40,
    61,
    26,
    17,
    0,
    1,
    60,
    51,
    30,
    4,
    22,
    25,
    54,
    21,
    56,
    59,
    6,
    63,
    57,
    62,
    11,
    36,
    20,
    34,
    44,
    52,
  ];

  static String mixinKey(String imgKey, String subKey) {
    final raw = imgKey + subKey;
    final buffer = StringBuffer();
    for (final index in mixinKeyEncTab) {
      buffer.write(raw[index]);
    }
    return buffer.toString().substring(0, 32);
  }

  static String signedQuery(
    Map<String, String> params,
    String mixin, {
    int? timestamp,
  }) {
    final all = Map<String, String>.of(params);
    all['wts'] =
        '${timestamp ?? DateTime.now().millisecondsSinceEpoch ~/ 1000}';
    final keys = all.keys.toList()..sort();
    final query = keys
        .map(
          (key) =>
              '${Uri.encodeQueryComponent(key)}='
              '${Uri.encodeQueryComponent(all[key]!.replaceAll(RegExp(r"[!'()*]"), ''))}',
        )
        .join('&');
    final signature = md5.convert(utf8.encode(query + mixin)).toString();
    return '$query&w_rid=$signature';
  }
}

class BilibiliDecodedPacket {
  const BilibiliDecodedPacket({
    required this.operation,
    required this.version,
    this.json,
  });

  final int operation;
  final int version;
  final Map<String, dynamic>? json;
}

class BilibiliProtocol {
  /// Decodes the 16-byte big-endian Bilibili live header and nested zlib packets.
  /// The live client authenticates with protover=2 so all message blobs are zlib.
  static List<BilibiliDecodedPacket> decode(Uint8List bytes) {
    final result = <BilibiliDecodedPacket>[];
    var offset = 0;
    while (offset + 16 <= bytes.length) {
      final view = ByteData.sublistView(bytes);
      final length = view.getUint32(offset, Endian.big);
      final headerLength = view.getUint16(offset + 4, Endian.big);
      final version = view.getUint16(offset + 6, Endian.big);
      final operation = view.getUint32(offset + 8, Endian.big);
      if (length < 16 || headerLength < 16 || offset + length > bytes.length) {
        throw const FormatException('Bilibili 弹幕包长度无效');
      }
      final body = bytes.sublist(offset + headerLength, offset + length);
      offset += length;
      if (operation == 5 && version == 2) {
        result.addAll(decode(Uint8List.fromList(zlib.decode(body))));
        continue;
      }
      Map<String, dynamic>? json;
      if (operation == 5 || operation == 8) {
        try {
          final decoded = jsonDecode(utf8.decode(body, allowMalformed: true));
          if (decoded is Map<String, dynamic>) json = decoded;
        } on FormatException {
          // Non-JSON op 5 payloads (e.g. a future protobuf command) are ignored.
        }
      }
      if (operation == 5 || operation == 8) {
        result.add(
          BilibiliDecodedPacket(
            operation: operation,
            version: version,
            json: json,
          ),
        );
      }
    }
    return result;
  }
}

class _ProtoReader {
  _ProtoReader(this.bytes);

  final Uint8List bytes;
  int offset = 0;

  bool get isDone => offset >= bytes.length;

  int readVarint() {
    var result = 0;
    var shift = 0;
    while (true) {
      if (offset >= bytes.length) {
        throw const FormatException('protobuf varint 截断');
      }
      final byte = bytes[offset++];
      result |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) {
        return result;
      }
      shift += 7;
      if (shift > 63) {
        throw const FormatException('protobuf varint 过长');
      }
    }
  }

  Uint8List readBytes() {
    final length = readVarint();
    if (length < 0 || offset + length > bytes.length) {
      throw const FormatException('protobuf 长度无效');
    }
    final value = bytes.sublist(offset, offset + length);
    offset += length;
    return value;
  }

  void skipField(int wireType) {
    switch (wireType) {
      case 0:
        readVarint();
      case 1:
        offset += 8;
      case 2:
        readBytes();
      case 5:
        offset += 4;
      default:
        throw const FormatException('protobuf wire type 不支持');
    }
  }
}

int _toInt(Object? value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}

num? _toNum(Object? value) {
  if (value is num) return value;
  return num.tryParse('$value');
}

LiveIncomingEvent? parseLiveEvent(Map<String, dynamic> message) {
  final command = (message['cmd'] as String? ?? '').split(':').first;
  final data = message['data'];
  if (command == 'DANMU_MSG') {
    final info = message['info'];
    if (info is! List || info.length < 3) return null;
    final text = '${info[1] ?? ''}'.trim();
    if (text.isEmpty) return null;
    final user = info[2];
    if (user is! List || user.length < 2) return null;
    return LiveIncomingEvent(
      kind: LiveEventKind.danmaku,
      uid: _toInt(user[0], 0),
      userName: '${user[1] ?? ''}'.trim().isEmpty ? '观众' : '${user[1]}'.trim(),
      text: text,
    );
  }
  if (command == 'INTERACT_WORD_V2' && data is Map) {
    final pb = data['pb'];
    if (pb is! String || pb.trim().isEmpty) return null;
    try {
      final normalized = pb.trim().replaceAll(RegExp(r'=+$'), '');
      final raw = base64.decode(base64.normalize(normalized));
      final reader = _ProtoReader(Uint8List.fromList(raw));
      var uid = 0;
      var uname = '';
      var msgType = 0;
      while (!reader.isDone) {
        final tag = reader.readVarint();
        final field = tag >> 3;
        final wire = tag & 7;
        if (wire == 0) {
          final value = reader.readVarint();
          if (field == 1) uid = value;
          if (field == 5) msgType = value;
        } else if (wire == 2) {
          final value = reader.readBytes();
          if (field == 2) {
            uname = utf8.decode(value, allowMalformed: true).trim();
          }
        } else {
          reader.skipField(wire);
        }
      }
      return _interactionEvent(uid, uname, msgType);
    } on FormatException {
      return null;
    }
  }
  if (command == 'INTERACT_WORD' && data is Map) {
    return _interactionEvent(
      _toInt(data['uid'], 0),
      '${data['uname'] ?? ''}'.trim(),
      _toInt(data['msg_type'], 0),
    );
  }
  if (command == 'SEND_GIFT' && data is Map) {
    final gift = '${data['giftName'] ?? data['gift_name'] ?? '礼物'}'.trim();
    final count = math.max(1, _toInt(data['num'], 1));
    final user = '${data['uname'] ?? ''}'.trim();
    if (user.isEmpty) return null;
    return LiveIncomingEvent(
      kind: LiveEventKind.gift,
      uid: _toInt(data['uid'], 0),
      userName: user,
      giftName: gift.isEmpty ? '礼物' : gift,
      count: count,
      price: _toNum(data['price'] ?? data['total_coin']),
      action: '送出礼物',
    );
  }
  if (command == 'GUARD_BUY' && data is Map) {
    final level = _toInt(data['guard_level'] ?? data['guardLevel'], 3);
    final guard = switch (level) {
      1 => '总督',
      2 => '提督',
      _ => '舰长',
    };
    final user = '${data['username'] ?? data['uname'] ?? ''}'.trim();
    if (user.isEmpty) return null;
    return LiveIncomingEvent(
      kind: LiveEventKind.guard,
      uid: _toInt(data['uid'], 0),
      userName: user,
      giftName: guard,
      count: math.max(1, _toInt(data['num'], 1)),
      price: _toNum(data['price']),
      action: '开通了$guard',
    );
  }
  if (command == 'SUPER_CHAT_MESSAGE' && data is Map) {
    final userInfo = data['user_info'];
    final user = '${userInfo is Map ? userInfo['uname'] ?? '' : ''}'.trim();
    final text = '${data['message'] ?? ''}'.trim();
    if (user.isEmpty || text.isEmpty) return null;
    return LiveIncomingEvent(
      kind: LiveEventKind.superChat,
      uid: _toInt(data['uid'], 0),
      userName: user,
      text: text,
      giftName: '醒目留言',
      price: _toNum(data['price']),
      action: '发送了醒目留言',
    );
  }
  return null;
}

LiveIncomingEvent? _interactionEvent(int uid, String uname, int msgType) {
  if (uname.isEmpty) return null;
  final kind = switch (msgType) {
    1 => LiveEventKind.enter,
    2 || 4 || 5 => LiveEventKind.follow,
    3 => LiveEventKind.share,
    _ => null,
  };
  if (kind == null) return null;
  final action = switch (kind) {
    LiveEventKind.enter => '进入直播间',
    LiveEventKind.follow => '关注了主播',
    LiveEventKind.share => '分享了直播间',
    _ => '',
  };
  return LiveIncomingEvent(
    kind: kind,
    uid: uid,
    userName: uname,
    action: action,
  );
}

String cleanLiveText(String value) =>
    value.replaceAll(RegExp(r'\s+'), ' ').trim();

String formatLiveNumber(num? value) {
  if (value == null) return '';
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(1);
}

String renderLiveMessage(
  LiveIncomingEvent event, {
  LiveTemplates templates = const LiveTemplates(),
  String? translatedText,
}) {
  final displayText = cleanLiveText(translatedText ?? event.text);
  final original = cleanLiveText(event.text);
  final template = switch (event.kind) {
    LiveEventKind.danmaku =>
      templates.danmaku.trim().isEmpty
          ? kDefaultLiveDanmakuTemplate
          : templates.danmaku,
    LiveEventKind.gift || LiveEventKind.guard =>
      templates.gift.trim().isEmpty ? kDefaultLiveGiftTemplate : templates.gift,
    LiveEventKind.superChat =>
      templates.superChat.trim().isEmpty
          ? kDefaultLiveSuperChatTemplate
          : templates.superChat,
    _ =>
      templates.welcome.trim().isEmpty
          ? kDefaultLiveWelcomeTemplate
          : templates.welcome,
  };
  final values = <String, String>{
    'user': cleanLiveText(event.userName),
    'text': displayText,
    'original': original,
    'gift': event.giftName,
    'count': '${event.count}',
    'price': formatLiveNumber(event.price),
    'action': event.action,
    'kind': event.kind.label,
  };
  var result = template;
  for (final entry in values.entries) {
    result = result.replaceAll('{${entry.key}}', entry.value);
  }
  return cleanLiveText(result);
}

String clipLiveMessage(String value) {
  var lines = value.split('\n');
  if (lines.length > kLiveChatboxMaxLines) {
    lines = lines.take(kLiveChatboxMaxLines).toList();
  }
  var result = lines.join('\n');
  if (result.length > kLiveChatboxMaxChars) {
    result = '${result.substring(0, kLiveChatboxMaxChars - 1)}…';
  }
  return result;
}

String normalizeLiveRoomId(String input) {
  final text = input.trim();
  final fromUrl = RegExp(
    r'(?:live\.bilibili\.com/|^live/)(?:h5/)?(\d+)',
    caseSensitive: false,
  ).firstMatch(text);
  final digits =
      fromUrl?.group(1) ?? RegExp(r'^\d+').firstMatch(text)?.group(0);
  final id = int.tryParse(digits ?? '');
  if (id == null || id <= 0) {
    throw const LiveClientException('请输入正确的哔哩哔哩直播间号，例如 21452505。');
  }
  return '$id';
}

Map<String, Object> buildBilibiliAuthPayload({
  required int roomId,
  required String token,
  required String buvid3,
}) {
  return <String, Object>{
    'uid': 0,
    'roomid': roomId,
    'protover': 2,
    'platform': 'web',
    'type': 2,
    'key': token,
    'buvid': buvid3,
  };
}

class BilibiliLiveClient {
  BilibiliLiveClient({
    required this.onEvent,
    required this.onStatus,
    required this.onRoomInfo,
  });

  final void Function(LiveIncomingEvent event) onEvent;
  final void Function(LiveClientStatus status) onStatus;
  final void Function(LiveRoomInfo room) onRoomInfo;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _heartbeat;
  Timer? _reconnectTimer;
  int _generation = 0;
  int _attempt = 0;
  int _hostIndex = 0;
  bool _closed = true;
  bool _connected = false;
  DateTime? _lastPacketAt;
  String _roomInput = '';
  String? _cookie;
  String? _buvid3;
  String? _mixin;
  DateTime? _credentialsAt;

  bool get isConnected => _connected && !_closed;

  Future<void> connect(String input) async {
    _closed = false;
    _attempt = 0;
    _hostIndex = 0;
    _roomInput = input;
    _generation++;
    final generation = _generation;
    _cancelNetwork();
    _emit(LiveClientPhase.connecting, '正在解析直播间…');
    await _begin(generation);
  }

  Future<void> disconnect() async {
    _closed = true;
    _generation++;
    _cancelNetwork();
    _attempt = 0;
    _connected = false;
    _emit(LiveClientPhase.disconnected, '未连接');
  }

  void dispose() {
    _closed = true;
    _generation++;
    _cancelNetwork();
    _attempt = 0;
    _connected = false;
  }

  bool _active(int generation) => !_closed && generation == _generation;

  void _emit(LiveClientPhase phase, String message) {
    onStatus(LiveClientStatus(phase, message));
  }

  void _cancelNetwork() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close());
    _connected = false;
  }

  Future<void> _begin(int generation) async {
    if (!_active(generation)) return;
    try {
      final requested = int.parse(normalizeLiveRoomId(_roomInput));
      final room = await _fetchRoomInfo(requested);
      if (!_active(generation)) return;
      onRoomInfo(room);
      final discovery = await _fetchDanmuInfo(room.roomId);
      if (!_active(generation)) return;
      if (discovery.hosts.isEmpty) {
        throw const LiveClientException('没有获取到可用的弹幕服务器。');
      }
      final host = discovery.hosts[_hostIndex % discovery.hosts.length];
      _hostIndex++;
      _emit(LiveClientPhase.connecting, '正在连接弹幕服务器…');
      final headers = <String, dynamic>{
        'User-Agent': _liveUserAgent,
        'Origin': 'https://live.bilibili.com',
        'Referer': 'https://live.bilibili.com/${room.roomId}',
      };
      final cookie = _cookie;
      if (cookie != null) {
        headers['Cookie'] = cookie;
      }
      final socket = await WebSocket.connect(
        'wss://${host.host}:${host.port}/sub',
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (!_active(generation)) {
        await socket.close();
        return;
      }
      _socket = socket;
      _lastPacketAt = DateTime.now();
      _subscription = socket.listen(
        (message) => _handleSocketMessage(
          message,
          generation,
          room.roomId,
          discovery.token,
        ),
        onError: (Object error) => _connectionLost(generation, '连接错误：$error'),
        onDone: () => _connectionLost(generation, '弹幕连接已断开'),
      );
      _sendAuth(socket, room.roomId, discovery.token);
      _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!_active(generation) || !identical(_socket, socket)) return;
        final last = _lastPacketAt;
        if (last != null &&
            DateTime.now().difference(last) > const Duration(seconds: 75)) {
          _connectionLost(generation, '心跳超时');
          return;
        }
        _sendPacket(socket, 2, '[object Object]');
      });
    } on Object catch (error) {
      if (_active(generation)) {
        _scheduleReconnect(generation, _friendlyError(error));
      }
    }
  }

  void _handleSocketMessage(
    dynamic message,
    int generation,
    int roomId,
    String token,
  ) {
    if (!_active(generation) || message is! List<int>) return;
    _lastPacketAt = DateTime.now();
    List<BilibiliDecodedPacket> packets;
    try {
      packets = BilibiliProtocol.decode(Uint8List.fromList(message));
    } on Object {
      return;
    }
    for (final packet in packets) {
      if (packet.operation == 8) {
        final code = packet.json?['code'];
        if (code == 0 && !_connected) {
          _connected = true;
          _attempt = 0;
          _emit(LiveClientPhase.connected, '已连接哔哩哔哩直播间 $roomId');
        } else if (code != 0) {
          _connectionLost(generation, 'Bilibili 弹幕鉴权失败（code=$code）');
          return;
        }
      } else if (packet.operation == 5 && packet.json != null) {
        try {
          final event = parseLiveEvent(packet.json!);
          if (event != null) onEvent(event);
        } on Object {
          // A single malformed event must never break the live connection.
        }
      }
    }
  }

  void _connectionLost(int generation, String reason) {
    if (!_active(generation)) return;
    _cancelNetwork();
    _scheduleReconnect(generation, reason);
  }

  void _scheduleReconnect(int generation, String reason) {
    if (!_active(generation)) return;
    _attempt++;
    final seconds = math.min(30, 1 << math.min(_attempt, 5));
    _emit(
      LiveClientPhase.reconnecting,
      '$reason · $seconds 秒后重连（第 $_attempt 次）',
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      if (_active(generation)) unawaited(_begin(generation));
    });
  }

  String _friendlyError(Object error) {
    final text = '$error'.replaceFirst('LiveClientException: ', '');
    if (text.contains('-352') || text.contains('-412')) {
      return 'Bilibili 接口触发风控，请稍后重试';
    }
    return text;
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    String referer = 'https://live.bilibili.com/',
    bool withCookie = false,
  }) async {
    final client = HttpClient()
      ..userAgent = _liveUserAgent
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      request.headers.set('Referer', referer);
      request.headers.set('Origin', 'https://live.bilibili.com');
      if (withCookie && _cookie != null) {
        request.headers.set('Cookie', _cookie!);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final text = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const LiveClientException('Bilibili 返回了无法识别的数据。');
      }
      return decoded;
    } on LiveClientException {
      rethrow;
    } on Object catch (error) {
      throw LiveClientException('网络请求失败：$error');
    } finally {
      client.close(force: true);
    }
  }

  Future<LiveRoomInfo> _fetchRoomInfo(int requestedRoom) async {
    final json = await _getJson(
      Uri.parse(
        'https://api.live.bilibili.com/room/v1/Room/get_info?room_id=$requestedRoom',
      ),
    );
    final code = _toInt(json['code'], -1);
    final data = json['data'];
    if (code != 0 || data is! Map) {
      throw LiveClientException(
        '获取直播间信息失败：${json['message'] ?? json['msg'] ?? 'code=$code'}',
      );
    }
    return LiveRoomInfo(
      roomId: _toInt(data['room_id'], requestedRoom),
      title: '${data['title'] ?? ''}'.trim().isEmpty
          ? '哔哩哔哩直播间'
          : '${data['title']}'.trim(),
      uname: '${data['uname'] ?? ''}'.trim().isEmpty
          ? null
          : '${data['uname']}'.trim(),
      liveStatus: _toInt(data['live_status'], 0),
      online: _toInt(data['online'], 0),
    );
  }

  Future<void> _ensureCredentials({bool force = false}) async {
    final fresh =
        _credentialsAt != null &&
        DateTime.now().difference(_credentialsAt!) < const Duration(hours: 2);
    if (!force && fresh && _cookie != null && _mixin != null) return;
    final finger = await _getJson(
      Uri.parse('https://api.bilibili.com/x/frontend/finger/spi'),
    );
    final fingerData = finger['data'];
    if (fingerData is! Map || fingerData['b_3'] is! String) {
      throw const LiveClientException('无法获取 Bilibili 匿名访问标识。');
    }
    _cookie = 'buvid3=${fingerData['b_3']}; buvid4=${fingerData['b_4'] ?? ''}';
    _buvid3 = '${fingerData['b_3']}';
    final nav = await _getJson(
      Uri.parse('https://api.bilibili.com/x/web-interface/nav'),
      referer: 'https://www.bilibili.com/',
      withCookie: true,
    );
    final wbi = nav['data'] is Map ? (nav['data'] as Map)['wbi_img'] : null;
    if (wbi is! Map) {
      throw const LiveClientException('无法获取 Bilibili WBI 签名密钥。');
    }
    final img = '${wbi['img_url']}'.split('/').last.split('.').first;
    final sub = '${wbi['sub_url']}'.split('/').last.split('.').first;
    if (img.length < 32 || sub.length < 32) {
      throw const LiveClientException('Bilibili WBI 签名密钥无效。');
    }
    _mixin = BilibiliSigner.mixinKey(img, sub);
    _credentialsAt = DateTime.now();
  }

  Future<_DanmuDiscovery> _fetchDanmuInfo(int roomId) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _ensureCredentials(force: attempt > 0);
        final query = BilibiliSigner.signedQuery(<String, String>{
          'id': '$roomId',
          'type': '0',
        }, _mixin!);
        final json = await _getJson(
          Uri.parse(
            'https://api.live.bilibili.com/xlive/web-room/v1/index/getDanmuInfo?$query',
          ),
          referer: 'https://live.bilibili.com/$roomId',
          withCookie: true,
        );
        final code = _toInt(json['code'], -1);
        final data = json['data'];
        if (code == 0 && data is Map && data['token'] is String) {
          final hosts = <_DanmuHost>[];
          for (final raw in (data['host_list'] as List? ?? const <Object?>[])) {
            if (raw is! Map) continue;
            final host = raw['host'];
            final port = _toInt(raw['wss_port'] ?? raw['port'], 0);
            if (host is String && host.isNotEmpty && port > 0) {
              hosts.add(_DanmuHost(host, port));
            }
          }
          return _DanmuDiscovery(data['token'] as String, hosts);
        }
        lastError = '${json['message'] ?? json['msg'] ?? 'code=$code'}';
      } on Object catch (error) {
        lastError = error;
      }
    }
    throw LiveClientException('获取弹幕服务器失败：$lastError');
  }

  void _sendAuth(WebSocket socket, int roomId, String token) {
    _sendPacket(
      socket,
      7,
      jsonEncode(
        buildBilibiliAuthPayload(
          roomId: roomId,
          token: token,
          buvid3: _buvid3 ?? '',
        ),
      ),
    );
  }

  void _sendPacket(WebSocket socket, int operation, String body) {
    final payload = utf8.encode(body);
    final data = ByteData(16);
    data.setUint32(0, 16 + payload.length, Endian.big);
    data.setUint16(4, 16, Endian.big);
    data.setUint16(6, 1, Endian.big);
    data.setUint32(8, operation, Endian.big);
    data.setUint32(12, 1, Endian.big);
    socket.add(data.buffer.asUint8List() + payload);
  }
}

class _DanmuHost {
  const _DanmuHost(this.host, this.port);
  final String host;
  final int port;
}

class _DanmuDiscovery {
  const _DanmuDiscovery(this.token, this.hosts);
  final String token;
  final List<_DanmuHost> hosts;
}
