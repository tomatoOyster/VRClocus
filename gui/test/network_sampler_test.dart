import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/network_sampler.dart';

NetworkSnapshot _snapshot({
  String adapterName = 'Test Wi-Fi',
  String ipv4Address = '192.168.1.50',
  bool online = true,
  int? latencyMs = 18,
  int? vrchatLatencyMs = 321,
  double? downloadBytesPerSecond = 625000,
  double? uploadBytesPerSecond = 125000,
}) {
  return NetworkSnapshot(
    adapterName: adapterName,
    ipv4Address: ipv4Address,
    adapterConnected: adapterName.isNotEmpty && ipv4Address.isNotEmpty,
    online: online,
    latencyMs: latencyMs,
    vrchatLatencyMs: vrchatLatencyMs,
    downloadBytesPerSecond: downloadBytesPerSecond,
    uploadBytesPerSecond: uploadBytesPerSecond,
    sampledAt: DateTime.utc(2026, 12, 26, 23, 15, 0),
  );
}

const _multilineDefault =
    'VRChat 321ms\n'
    'Ping 18ms\n'
    'Down 5.00Mbps\n'
    'Up 1.00Mbps\n'
    'IP 192.168.1.50\n'
    'Adapter Test Wi-Fi';

void main() {
  group('network message', () {
    test('formats the default network status as a multiline message', () {
      expect(
        buildNetworkMessage(_snapshot(), const NetworkDisplayOptions()),
        _multilineDefault,
      );
      expect(_multilineDefault.split('\n').length, 6);
    });

    test('supports the previous single-line style', () {
      expect(
        buildNetworkMessage(
          _snapshot(),
          const NetworkDisplayOptions(multiline: false),
        ),
        'VRChat 321ms | Ping 18ms | Down 5.00Mbps | Up 1.00Mbps | '
        'IP 192.168.1.50 | Adapter Test Wi-Fi',
      );
    });

    test('honors visibility toggles independently', () {
      expect(
        buildNetworkMessage(
          _snapshot(),
          const NetworkDisplayOptions(
            showStatus: false,
            showPing: false,
            showDownload: false,
            showUpload: false,
            showAdapter: false,
            multiline: false,
          ),
        ),
        'IP 192.168.1.50',
      );
      expect(
        buildNetworkMessage(
          _snapshot(),
          const NetworkDisplayOptions(
            showDownload: false,
            showUpload: false,
            showIp: false,
            showAdapter: false,
          ),
        ),
        'VRChat 321ms\nPing 18ms',
      );
    });

    test('reports a VRChat timeout when that latency is unavailable', () {
      expect(
        buildNetworkMessage(
          _snapshot(online: false, latencyMs: null, vrchatLatencyMs: null),
          const NetworkDisplayOptions(
            showPing: true,
            showDownload: false,
            showUpload: false,
            showIp: false,
            showAdapter: false,
          ),
        ),
        'VRChat timeout',
      );
    });

    test('returns empty when selected data is unavailable', () {
      expect(
        buildNetworkMessage(
          _snapshot(
            adapterName: '',
            ipv4Address: '',
            online: false,
            latencyMs: null,
            downloadBytesPerSecond: null,
            uploadBytesPerSecond: null,
          ),
          const NetworkDisplayOptions(showStatus: false),
        ),
        isEmpty,
      );
    });

    test('applies prefix and suffix and truncates to 144 chars', () {
      final message = buildNetworkMessage(
        _snapshot(adapterName: 'Adapter-' * 20),
        const NetworkDisplayOptions(
          multiline: false,
          showStatus: false,
          showPing: false,
          showDownload: false,
          showUpload: false,
          showIp: false,
          prefix: '[NET]',
          suffix: '#WiFi',
        ),
      );
      expect(message.length, lessThanOrEqualTo(144));
      expect(message, startsWith('[NET] Adapter Adapter-'));
      expect(message, endsWith('...'));
    });

    test('formats rates across bps, Kbps, Mbps, and Gbps', () {
      expect(formatNetworkRate(100), '800bps');
      expect(formatNetworkRate(1250), '10.0Kbps');
      expect(formatNetworkRate(625000), '5.00Mbps');
      expect(formatNetworkRate(125000000), '1.00Gbps');
    });

    test('validates IPv4 ping targets', () {
      expect(isValidIPv4Target('223.5.5.5'), isTrue);
      expect(isValidIPv4Target('1.1.1.1'), isTrue);
      expect(isValidIPv4Target(''), isFalse);
      expect(isValidIPv4Target('223.5.5'), isFalse);
      expect(isValidIPv4Target('999.1.1.1'), isFalse);
      expect(isValidIPv4Target('example.com'), isFalse);
    });
  });

  test('WindowsNetworkSource reads live Windows network state', () async {
    if (!Platform.isWindows) {
      return;
    }
    final source = WindowsNetworkSource(pingTimeoutMs: 1000);
    try {
      final snapshot = await source.sample('223.5.5.5');
      expect(snapshot.adapterName, isNotEmpty);
      expect(isValidIPv4Target(snapshot.ipv4Address), isTrue);
      expect(snapshot.online, isTrue);
      expect(snapshot.latencyMs, isNotNull);
      expect(snapshot.latencyMs!, greaterThanOrEqualTo(0));
      expect(snapshot.vrchatLatencyMs, isNotNull);
      expect(snapshot.vrchatLatencyMs!, greaterThanOrEqualTo(0));
      expect(snapshot.downloadBytesPerSecond, isNotNull);
      expect(snapshot.uploadBytesPerSecond, isNotNull);
      expect(snapshot.downloadBytesPerSecond!, greaterThanOrEqualTo(0));
      expect(snapshot.uploadBytesPerSecond!, greaterThanOrEqualTo(0));
    } finally {
      source.dispose();
    }
  });
}
