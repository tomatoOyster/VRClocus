import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

class NetworkSnapshot {
  const NetworkSnapshot({
    required this.adapterName,
    required this.ipv4Address,
    required this.adapterConnected,
    required this.online,
    required this.latencyMs,
    this.vrchatLatencyMs,
    required this.downloadBytesPerSecond,
    required this.uploadBytesPerSecond,
    required this.sampledAt,
  });

  final String adapterName;
  final String ipv4Address;
  final bool adapterConnected;
  final bool online;
  final int? latencyMs;
  final int? vrchatLatencyMs;
  final double? downloadBytesPerSecond;
  final double? uploadBytesPerSecond;
  final DateTime sampledAt;
}

class NetworkDisplayOptions {
  const NetworkDisplayOptions({
    this.showStatus = true,
    this.showPing = true,
    this.showDownload = true,
    this.showUpload = true,
    this.showIp = true,
    this.showAdapter = true,
    this.multiline = true,
    this.prefix = '',
    this.suffix = '',
  });

  final bool showStatus;
  final bool showPing;
  final bool showDownload;
  final bool showUpload;
  final bool showIp;
  final bool showAdapter;
  final bool multiline;
  final String prefix;
  final String suffix;

  bool get hasAnyContent =>
      showStatus ||
      showPing ||
      showDownload ||
      showUpload ||
      showIp ||
      showAdapter;
}

abstract class NetworkSource {
  Future<NetworkSnapshot> sample(String pingTarget);

  void dispose() {}
}

bool isValidIPv4Target(String value) => _parseIPv4(value) != null;

List<int>? _parseIPv4(String value) {
  final parts = value.trim().split('.');
  if (parts.length != 4) {
    return null;
  }
  final result = <int>[];
  for (final part in parts) {
    final octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) {
      return null;
    }
    result.add(octet);
  }
  return result;
}

String formatNetworkRate(double bytesPerSecond) {
  final bitsPerSecond = bytesPerSecond * 8;
  if (bitsPerSecond >= 1e9) {
    return '${(bitsPerSecond / 1e9).toStringAsFixed(2)}Gbps';
  }
  if (bitsPerSecond >= 1e6) {
    return '${(bitsPerSecond / 1e6).toStringAsFixed(2)}Mbps';
  }
  if (bitsPerSecond >= 1e3) {
    return '${(bitsPerSecond / 1e3).toStringAsFixed(1)}Kbps';
  }
  return '${bitsPerSecond.round()}bps';
}

String buildNetworkMessage(
  NetworkSnapshot snapshot,
  NetworkDisplayOptions options, {
  int maxLength = 144,
}) {
  final parts = <String>[];
  if (options.showStatus) {
    final vrchatLatency = snapshot.vrchatLatencyMs;
    parts.add(
      vrchatLatency == null ? 'VRChat timeout' : 'VRChat ${vrchatLatency}ms',
    );
  }
  if (options.showPing && snapshot.latencyMs != null) {
    parts.add('Ping ${snapshot.latencyMs}ms');
  }
  if (options.showDownload && snapshot.downloadBytesPerSecond != null) {
    parts.add('Down ${formatNetworkRate(snapshot.downloadBytesPerSecond!)}');
  }
  if (options.showUpload && snapshot.uploadBytesPerSecond != null) {
    parts.add('Up ${formatNetworkRate(snapshot.uploadBytesPerSecond!)}');
  }
  final ip = _ascii(snapshot.ipv4Address);
  if (options.showIp && ip.isNotEmpty) {
    parts.add('IP $ip');
  }
  final adapter = _ascii(snapshot.adapterName);
  if (options.showAdapter && adapter.isNotEmpty) {
    parts.add('Adapter $adapter');
  }
  if (parts.isEmpty) {
    return '';
  }

  final separator = options.multiline ? '\n' : ' | ';
  final prefix = _cleanAffix(options.prefix);
  final suffix = _cleanAffix(options.suffix);
  final prefixPart = prefix.isEmpty ? '' : '$prefix ';
  final suffixPart = suffix.isEmpty ? '' : ' $suffix';
  final full = '$prefixPart${parts.join(separator)}$suffixPart';
  if (full.length <= maxLength) {
    return full;
  }
  return _truncate(full, maxLength);
}

/// Reads adapter, IPv4, ICMP latency, and network throughput on Windows.
class WindowsNetworkSource implements NetworkSource {
  WindowsNetworkSource({this.pingTimeoutMs = 600})
    : _pinger = _IcmpPinger(),
      _rateSampler = _PdhNetworkRateSampler();

  final int pingTimeoutMs;
  final _IcmpPinger _pinger;
  final _PdhNetworkRateSampler _rateSampler;
  int? _vrchatLatencyMs;
  DateTime? _vrchatLatencyAt;

  @override
  Future<NetworkSnapshot> sample(String pingTarget) async {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    final primary = _pickPrimaryAdapter(interfaces);
    final adapterName = primary?.name ?? '';
    final ip = primary != null && primary.addresses.isNotEmpty
        ? primary.addresses.first.address
        : '';
    final rates = _rateSampler.sample();
    final latency = ip.isEmpty
        ? null
        : _pinger.ping(pingTarget, timeoutMs: pingTimeoutMs);
    int? vrchatLatency;
    if (ip.isNotEmpty) {
      final now = DateTime.now();
      final lastProbe = _vrchatLatencyAt;
      if (lastProbe == null ||
          now.difference(lastProbe) >= const Duration(seconds: 5)) {
        try {
          _vrchatLatencyMs = await Isolate.run(
            () => _probeVrChatLatency(pingTimeoutMs),
          );
        } on Object {
          _vrchatLatencyMs = null;
        }
        _vrchatLatencyAt = now;
      }
      vrchatLatency = _vrchatLatencyMs;
    }
    return NetworkSnapshot(
      adapterName: adapterName,
      ipv4Address: ip,
      adapterConnected: primary != null,
      online: latency != null,
      latencyMs: latency,
      vrchatLatencyMs: vrchatLatency,
      downloadBytesPerSecond: rates.downloadBytesPerSecond,
      uploadBytesPerSecond: rates.uploadBytesPerSecond,
      sampledAt: DateTime.now(),
    );
  }

  @override
  void dispose() {
    _pinger.dispose();
    _rateSampler.dispose();
  }
}

NetworkInterface? _pickPrimaryAdapter(List<NetworkInterface> interfaces) {
  final candidates = interfaces
      .where((interface) => interface.addresses.isNotEmpty)
      .toList();
  if (candidates.isEmpty) {
    return null;
  }
  NetworkInterface? best;
  var bestScore = -1;
  for (final interface in candidates) {
    if (_virtualAdapterPattern.hasMatch(interface.name)) {
      continue;
    }
    var score = 0;
    if (_physicalAdapterPattern.hasMatch(interface.name)) {
      score += 2;
    }
    if (interface.addresses.any((address) => _isPrivateIPv4(address.address))) {
      score += 1;
    }
    if (score > bestScore) {
      best = interface;
      bestScore = score;
    }
  }
  return best ?? candidates.first;
}

final RegExp _virtualAdapterPattern = RegExp(
  r'vmware|vmnet|virtual|vethernet|hyper-v|vbox|virtualbox|docker|wsl|'
  r'loopback|tailscale|zerotier|wireguard|wintun|tap\d|tun\d',
  caseSensitive: false,
);
final RegExp _physicalAdapterPattern = RegExp(
  r'wlan|wi-fi|wifi|wireless|ethernet|以太网|无线',
  caseSensitive: false,
);

bool _isPrivateIPv4(String value) {
  final octets = _parseIPv4(value);
  if (octets == null) {
    return false;
  }
  return octets[0] == 10 ||
      (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) ||
      (octets[0] == 192 && octets[1] == 168);
}

String _ascii(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 32 && rune <= 126) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().trim();
}

String _cleanAffix(String value) {
  return value.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
}

String _truncate(String value, int maxLength) {
  if (value.length <= maxLength) {
    return value;
  }
  if (maxLength <= 3) {
    return value.substring(0, maxLength);
  }
  var shortened = value.substring(0, maxLength - 3).trimRight();
  while (shortened.endsWith('|') ||
      shortened.endsWith('/') ||
      shortened.endsWith(':')) {
    shortened = shortened.substring(0, shortened.length - 1).trimRight();
  }
  return '$shortened...';
}

class _IcmpPinger {
  _IcmpPinger() {
    try {
      final library = DynamicLibrary.open('iphlpapi.dll');
      _createFile = library
          .lookupFunction<_IcmpCreateFileNative, _IcmpCreateFileDart>(
            'IcmpCreateFile',
          );
      _closeHandle = library
          .lookupFunction<_IcmpCloseHandleNative, _IcmpCloseHandleDart>(
            'IcmpCloseHandle',
          );
      _sendEcho = library
          .lookupFunction<_IcmpSendEchoNative, _IcmpSendEchoDart>(
            'IcmpSendEcho',
          );
      _available = true;
    } on Object {
      _available = false;
    }
  }

  bool _available = false;
  _IcmpCreateFileDart? _createFile;
  _IcmpCloseHandleDart? _closeHandle;
  _IcmpSendEchoDart? _sendEcho;

  int? ping(String target, {required int timeoutMs}) {
    final octets = _parseIPv4(target);
    final createFile = _createFile;
    final closeHandle = _closeHandle;
    final sendEcho = _sendEcho;
    if (!_available ||
        octets == null ||
        createFile == null ||
        closeHandle == null ||
        sendEcho == null) {
      return null;
    }
    final handle = createFile();
    if (handle == 0 || handle == -1) {
      return null;
    }
    final reply = calloc<Uint8>(128);
    final request = calloc<Uint8>(8);
    try {
      final address =
          octets[0] | (octets[1] << 8) | (octets[2] << 16) | (octets[3] << 24);
      final replies = sendEcho(
        handle,
        address,
        request.cast<Void>(),
        8,
        nullptr,
        reply.cast<Void>(),
        128,
        timeoutMs,
      );
      if (replies == 0) {
        return null;
      }
      final data = ByteData.sublistView(reply.asTypedList(128));
      if (data.getUint32(4, Endian.host) != 0) {
        return null;
      }
      return data.getUint32(8, Endian.host);
    } finally {
      calloc.free(reply);
      calloc.free(request);
      closeHandle(handle);
    }
  }

  void dispose() {}
}

/// Resolves VRChat's service latency, preferring vrchat.com itself.
///
/// Some networks block or hijack vrchat.com; in that case the fallback is
/// VRChat's API domain, which is the service VRChat itself connects to.
Future<int?> _probeVrChatLatency(int timeoutMs) async {
  for (final host in const <String>['vrchat.com', 'api.vrchat.cloud']) {
    try {
      final addresses = await InternetAddress.lookup(host);
      final ipv4 = addresses.where(
        (address) => address.type == InternetAddressType.IPv4,
      );
      if (ipv4.isEmpty) {
        continue;
      }
      final pinger = _IcmpPinger();
      try {
        final latency = pinger.ping(ipv4.first.address, timeoutMs: timeoutMs);
        if (latency != null) {
          return latency;
        }
      } finally {
        pinger.dispose();
      }
    } on Object {
      // Try the next host.
    }
  }
  return null;
}

typedef _IcmpCreateFileNative = IntPtr Function();
typedef _IcmpCreateFileDart = int Function();
typedef _IcmpCloseHandleNative = Int32 Function(IntPtr);
typedef _IcmpCloseHandleDart = int Function(int);
typedef _IcmpSendEchoNative = Uint32 Function(
  IntPtr,
  Uint32,
  Pointer<Void>,
  Uint16,
  Pointer<Void>,
  Pointer<Void>,
  Uint32,
  Uint32,
);
typedef _IcmpSendEchoDart = int Function(
  int,
  int,
  Pointer<Void>,
  int,
  Pointer<Void>,
  Pointer<Void>,
  int,
  int,
);

class _NetworkRates {
  const _NetworkRates({this.downloadBytesPerSecond, this.uploadBytesPerSecond});

  final double? downloadBytesPerSecond;
  final double? uploadBytesPerSecond;
}

class _PdhNetworkRateSampler {
  bool _available = false;
  int _query = 0;
  int _downloadCounter = 0;
  int _uploadCounter = 0;
  _NetworkRates _last = const _NetworkRates();

  _NetPdhOpenQueryDart? _openQuery;
  _NetPdhCloseQueryDart? _closeQuery;
  _NetPdhAddCounterDart? _addCounterNative;
  _NetPdhCollectDart? _collect;
  _NetPdhGetArrayDart? _getArray;

  _PdhNetworkRateSampler() {
    try {
      final pdh = DynamicLibrary.open('pdh.dll');
      _openQuery = pdh
          .lookupFunction<_NetPdhOpenQueryNative, _NetPdhOpenQueryDart>(
            'PdhOpenQueryW',
          );
      _closeQuery = pdh
          .lookupFunction<_NetPdhCloseQueryNative, _NetPdhCloseQueryDart>(
            'PdhCloseQuery',
          );
      _addCounterNative = pdh
          .lookupFunction<_NetPdhAddCounterNative, _NetPdhAddCounterDart>(
            'PdhAddEnglishCounterW',
          );
      _collect = pdh.lookupFunction<_NetPdhCollectNative, _NetPdhCollectDart>(
        'PdhCollectQueryData',
      );
      _getArray = pdh
          .lookupFunction<_NetPdhGetArrayNative, _NetPdhGetArrayDart>(
            'PdhGetFormattedCounterArrayW',
          );

      final query = calloc<IntPtr>();
      try {
        final open = _openQuery!;
        if (open(nullptr, 0, query) != 0 || query.value == 0) {
          return;
        }
        _query = query.value;
      } finally {
        calloc.free(query);
      }

      final download = _addCounter(r'\Network Interface(*)\Bytes Received/sec');
      final upload = _addCounter(r'\Network Interface(*)\Bytes Sent/sec');
      if (download == 0 || upload == 0) {
        dispose();
        return;
      }
      _downloadCounter = download;
      _uploadCounter = upload;
      _available = true;
      _collect?.call(_query);
    } on Object {
      _available = false;
    }
  }

  int _addCounter(String path) {
    final add = _addCounterNative;
    if (add == null) {
      return 0;
    }
    final pathPtr = path.toNativeUtf16();
    final out = calloc<IntPtr>();
    try {
      if (add(_query, pathPtr, 0, out) != 0) {
        return 0;
      }
      return out.value;
    } finally {
      calloc.free(pathPtr);
      calloc.free(out);
    }
  }

  _NetworkRates sample() {
    if (!_available || _query == 0) {
      return _last;
    }
    final collect = _collect;
    if (collect == null || collect(_query) != 0) {
      return _last;
    }
    final download = _readArray(_downloadCounter);
    final upload = _readArray(_uploadCounter);
    if (download == null && upload == null) {
      return _last;
    }

    final byName = <String, List<double>>{};
    if (download != null) {
      for (final item in download) {
        byName.putIfAbsent(item.$1, () => <double>[0, 0])[0] = item.$2;
      }
    }
    if (upload != null) {
      for (final item in upload) {
        byName.putIfAbsent(item.$1, () => <double>[0, 0])[1] = item.$2;
      }
    }
    if (byName.isEmpty) {
      _last = const _NetworkRates(
        downloadBytesPerSecond: 0,
        uploadBytesPerSecond: 0,
      );
      return _last;
    }

    String? selected;
    var highestTotal = -1.0;
    for (final entry in byName.entries) {
      final total = entry.value[0] + entry.value[1];
      if (total > highestTotal) {
        highestTotal = total;
        selected = entry.key;
      }
    }
    final values = byName[selected]!;
    _last = _NetworkRates(
      downloadBytesPerSecond: values[0],
      uploadBytesPerSecond: values[1],
    );
    return _last;
  }

  List<(String, double)>? _readArray(int counter) {
    final formatted = _getArray;
    if (counter == 0 || formatted == null) {
      return null;
    }
    final bufferSize = calloc<Uint32>();
    final itemCount = calloc<Uint32>();
    try {
      var status = formatted(
        counter,
        _netPdhFmtDouble,
        bufferSize,
        itemCount,
        nullptr,
      );
      if (status != 0 && status != _netPdhMoreData) {
        return null;
      }
      if (bufferSize.value == 0 || itemCount.value == 0) {
        return const <(String, double)>[];
      }
      final buffer = calloc<Uint8>(bufferSize.value);
      try {
        final size = calloc<Uint32>()..value = bufferSize.value;
        final count = calloc<Uint32>();
        try {
          status = formatted(
            counter,
            _netPdhFmtDouble,
            size,
            count,
            buffer.cast<_NetPdhFmtCounterValueItem>(),
          );
          if (status != 0) {
            return null;
          }
          final items = buffer.cast<_NetPdhFmtCounterValueItem>();
          final result = <(String, double)>[];
          for (var i = 0; i < count.value; i++) {
            final item = items[i];
            if (item.name == nullptr) {
              continue;
            }
            final valueStatus = item.value.cStatus;
            if (valueStatus != 0 && valueStatus != 1) {
              continue;
            }
            result.add((item.name.toDartString(), item.value.doubleValue));
          }
          return result;
        } finally {
          calloc.free(size);
          calloc.free(count);
        }
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(bufferSize);
      calloc.free(itemCount);
    }
  }

  void dispose() {
    final close = _closeQuery;
    final query = _query;
    if (query != 0 && close != null) {
      close(query);
    }
    _query = 0;
    _available = false;
  }
}

const int _netPdhFmtDouble = 0x00000200;
const int _netPdhMoreData = -2147481646;

final class _NetPdhFmtCounterValue extends Struct {
  @Uint32()
  external int cStatus;

  @Uint32()
  external int reserved;

  @Double()
  external double doubleValue;
}

final class _NetPdhFmtCounterValueItem extends Struct {
  external Pointer<Utf16> name;

  external _NetPdhFmtCounterValue value;
}

typedef _NetPdhOpenQueryNative = Int32 Function(
  Pointer<Utf16>,
  IntPtr,
  Pointer<IntPtr>,
);
typedef _NetPdhOpenQueryDart = int Function(
  Pointer<Utf16>,
  int,
  Pointer<IntPtr>,
);
typedef _NetPdhCloseQueryNative = Int32 Function(IntPtr);
typedef _NetPdhCloseQueryDart = int Function(int);
typedef _NetPdhAddCounterNative = Int32 Function(
  IntPtr,
  Pointer<Utf16>,
  IntPtr,
  Pointer<IntPtr>,
);
typedef _NetPdhAddCounterDart = int Function(
  int,
  Pointer<Utf16>,
  int,
  Pointer<IntPtr>,
);
typedef _NetPdhCollectNative = Int32 Function(IntPtr);
typedef _NetPdhCollectDart = int Function(int);
typedef _NetPdhGetArrayNative = Int32 Function(
  IntPtr,
  Uint32,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_NetPdhFmtCounterValueItem>,
);
typedef _NetPdhGetArrayDart = int Function(
  int,
  int,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_NetPdhFmtCounterValueItem>,
);
