import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vrc_clock/vrc_clock.dart';

/// Resolves the configured OSC target to a socket address.
typedef HostResolver = Future<InternetAddress> Function(String host);

/// Delivers one chatbox message to the OSC target.
typedef MessageSender = Future<void> Function(
  InternetAddress host,
  int port,
  String message,
);

/// Immutable settings for one run or one immediate send.
class ClockRunConfig {
  const ClockRunConfig({
    required this.interval,
    required this.timeZone,
    required this.showDate,
    required this.showUtc,
    required this.precision,
    required this.host,
    required this.port,
  });

  final Duration interval;
  final ClockTimeZone timeZone;
  final bool showDate;
  final bool showUtc;
  final ClockPrecision precision;
  final String host;
  final int port;

  String messageAt(DateTime instant) {
    return formatClockMessage(
      instant,
      timeZone: timeZone,
      showDate: showDate,
      showUtc: showUtc,
      precision: precision,
    );
  }
}

/// Drives the repeating OSC send loop for the desktop UI.
///
/// The runner is independent of widgets, so timer behavior, retries, and
/// message contents can be tested with an injected clock and sender.
class ClockRunner extends ChangeNotifier {
  ClockRunner({
    DateTime Function()? now,
    HostResolver? resolveHost,
    MessageSender? sendMessage,
  }) : now = now ?? DateTime.now,
       _resolveHost = resolveHost ?? _defaultResolveHost,
       _sendMessage = sendMessage ?? _defaultSendMessage;

  final DateTime Function() now;
  final HostResolver _resolveHost;
  final MessageSender _sendMessage;

  ClockRunConfig? _activeConfig;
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

  /// Starts sending immediately, then again after every [config.interval].
  void start(ClockRunConfig config) {
    if (_activeConfig != null) {
      return;
    }
    _lastError = null;
    _activeConfig = config;
    _timer = Timer.periodic(config.interval, (_) => unawaited(_sendActive()));
    _notify();
    unawaited(_sendActive());
  }

  /// Stops the timer. A send that is already in flight is allowed to finish.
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

  /// Sends one message without starting the repeating timer.
  Future<bool> sendOnce(ClockRunConfig config) async {
    if (_activeConfig != null) {
      return false;
    }
    return _send(config);
  }

  /// Clears a previous failure after the user edits the settings.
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

  Future<bool> _send(ClockRunConfig config) async {
    if (_busy) {
      return false;
    }

    _busy = true;
    _notify();
    final message = config.messageAt(now());
    try {
      final address = await _resolveHost(config.host);
      await _sendMessage(address, config.port, message);
      _sendCount++;
      _lastSentAt = now();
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
