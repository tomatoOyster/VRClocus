import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vrc_clock/vrc_clock.dart';

import 'clock_runner.dart' show HostResolver, MessageSender;
import 'hardware_sampler.dart';

class HardwareRunConfig {
  const HardwareRunConfig({
    required this.interval,
    required this.host,
    required this.port,
    required this.options,
  });

  final Duration interval;
  final String host;
  final int port;
  final HardwareDisplayOptions options;
}

typedef HardwareMessageBuilder = String Function(HardwareRunConfig config);

/// Repeating OSC sender for hardware status messages.
class HardwareRunner extends ChangeNotifier {
  HardwareRunner({
    required this.messageBuilder,
    HostResolver? resolveHost,
    MessageSender? sendMessage,
  }) : _resolveHost = resolveHost ?? _defaultResolveHost,
       _sendMessage = sendMessage ?? _defaultSendMessage;

  final HardwareMessageBuilder messageBuilder;
  final HostResolver _resolveHost;
  final MessageSender _sendMessage;

  HardwareRunConfig? _activeConfig;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;
  int _sendCount = 0;
  DateTime? _lastSentAt;
  String? _lastError;

  bool get isRunning => _activeConfig != null;
  bool get isBusy => _busy;
  int get sendCount => _sendCount;
  DateTime? get lastSentAt => _lastSentAt;
  String? get lastError => _lastError;

  void start(HardwareRunConfig config) {
    if (_activeConfig != null) {
      return;
    }
    _lastError = null;
    _activeConfig = config;
    _timer = Timer.periodic(config.interval, (_) => unawaited(_sendActive()));
    _notify();
    unawaited(_sendActive());
  }

  void stop() {
    if (_activeConfig == null) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    _activeConfig = null;
    _lastError = null;
    _notify();
  }

  Future<bool> sendOnce(HardwareRunConfig config) async {
    if (_activeConfig != null) {
      return false;
    }
    return _send(config);
  }

  void clearError() {
    if (_lastError == null) {
      return;
    }
    _lastError = null;
    _notify();
  }

  Future<void> _sendActive() async {
    final config = _activeConfig;
    if (config == null) {
      return;
    }
    await _send(config);
  }

  Future<bool> _send(HardwareRunConfig config) async {
    if (_busy) {
      return false;
    }

    _busy = true;
    _notify();
    try {
      final message = messageBuilder(config);
      if (message.isEmpty) {
        _lastError = '没有可发送的硬件信息。';
        return false;
      }
      final address = await _resolveHost(config.host);
      await _sendMessage(address, config.port, message);
      _sendCount++;
      _lastSentAt = DateTime.now();
      _lastError = null;
      return true;
    } on SocketException catch (error) {
      _lastError = error.message;
      return false;
    } on ArgumentError catch (error) {
      _lastError = error.message?.toString() ?? error.toString();
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

Future<InternetAddress> _defaultResolveHost(String host) async {
  final literal = InternetAddress.tryParse(host);
  if (literal != null) {
    return literal;
  }
  final addresses = await InternetAddress.lookup(host);
  if (addresses.isEmpty) {
    throw SocketException('找不到主机 "$host" 对应的地址。');
  }
  for (final address in addresses) {
    if (address.type == InternetAddressType.IPv4) {
      return address;
    }
  }
  return addresses.first;
}

Future<void> _defaultSendMessage(
  InternetAddress host,
  int port,
  String message,
) {
  return VrChatChatboxClient(
    host: host,
    port: port,
  ).sendChatboxMessage(message);
}
