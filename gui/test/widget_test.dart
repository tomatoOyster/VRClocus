import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vrc_clock_gui/src/app_settings.dart';
import 'package:vrc_clock_gui/src/app.dart';
import 'package:vrc_clock_gui/src/clock_runner.dart';
import 'package:vrc_clock_gui/src/external_links.dart';
import 'package:vrc_clock_gui/src/hardware_runner.dart';
import 'package:vrc_clock_gui/src/hardware_sampler.dart';
import 'package:vrc_clock_gui/src/location_sampler.dart';
import 'package:vrc_clock_gui/src/network_runner.dart';
import 'package:vrc_clock_gui/src/network_sampler.dart';
import 'package:vrc_clock_gui/src/settings_backup.dart';
import 'package:vrc_clock_gui/src/translation_service.dart';
import 'package:vrc_clock_gui/src/update_service.dart';

const int _gib = 1024 * 1024 * 1024;

final HardwareSnapshot _fixedHardware = HardwareSnapshot(
  cpuName: 'Test CPU',
  gpuName: 'Test GPU',
  logicalProcessors: 8,
  cpuUsagePercent: 12.4,
  cpuFrequencyMhz: 2400,
  gpuUsagePercent: 38,
  gpuMemoryUsedBytes: 4 * _gib,
  gpuMemoryTotalBytes: 8 * _gib,
  gpuMemoryShared: true,
  memoryUsedBytes: 8 * _gib,
  memoryTotalBytes: 16 * _gib,
  diskUsedBytes: 100 * _gib,
  diskTotalBytes: 200 * _gib,
  diskLabel: 'C:',
  uptime: const Duration(hours: 2),
  sampledAt: DateTime.utc(2026, 12, 20, 4, 45, 21),
);

final NetworkSnapshot _fixedNetwork = NetworkSnapshot(
  adapterName: 'Test Wi-Fi',
  ipv4Address: '192.168.1.50',
  adapterConnected: true,
  online: true,
  latencyMs: 18,
  vrchatLatencyMs: 321,
  downloadBytesPerSecond: 625000,
  uploadBytesPerSecond: 125000,
  sampledAt: DateTime.utc(2026, 12, 26, 23, 15),
);

final LocationSnapshot _fixedLocation = LocationSnapshot(
  latitude: 31.23046,
  longitude: 121.47372,
  accuracyMeters: 25.4,
  positionSource: 'WiFi',
  capturedAt: DateTime.utc(2026, 12, 27, 8, 30),
);

class _FakeHardwareSource implements HardwareSource {
  _FakeHardwareSource(this.snapshot);

  HardwareSnapshot snapshot;

  @override
  HardwareSnapshot sample() => snapshot;

  @override
  void dispose() {}
}

class _FakeNetworkSource implements NetworkSource {
  _FakeNetworkSource(this.snapshot);

  NetworkSnapshot snapshot;
  int sampleCount = 0;
  String? lastTarget;

  @override
  Future<NetworkSnapshot> sample(String pingTarget) async {
    sampleCount++;
    lastTarget = pingTarget;
    return snapshot;
  }

  @override
  void dispose() {}
}

class _FakeLocationSource extends LocationSource {
  _FakeLocationSource(this.snapshot);

  LocationSnapshot snapshot;
  int calls = 0;

  @override
  Future<LocationSnapshot> read() async {
    calls++;
    return snapshot;
  }
}

class _MemorySettingsStore implements SettingsStore {
  AppSettings? value;

  @override
  AppSettings load() => value ?? const AppSettings();

  @override
  void save(AppSettings settings) {
    value = settings;
  }
}

class _FakeTranslationService extends TranslationService {
  _FakeTranslationService({this.handler, this.modelHandler});

  final Future<String> Function(String text, TranslationTarget target)? handler;
  final Future<List<String>> Function(TranslationConfig config)? modelHandler;
  int calls = 0;
  int fetchModelCalls = 0;
  String? lastText;
  TranslationConfig? lastConfig;
  TranslationConfig? lastFetchConfig;

  @override
  Future<String> translate({
    required String text,
    required TranslationConfig config,
  }) async {
    calls++;
    lastText = text;
    lastConfig = config;
    return handler?.call(text, config.target) ?? 'Hello';
  }

  @override
  Future<List<String>> fetchModels(TranslationConfig config) async {
    fetchModelCalls++;
    lastFetchConfig = config;
    return modelHandler?.call(config) ??
        const <String>['deepseek-chat', 'deepseek-reasoner'];
  }
}

ClockRunner _buildRunner({
  DateTime Function()? now,
  MessageSender? sendMessage,
  HostResolver? resolveHost,
}) {
  final runner = ClockRunner(
    now: now ?? () => DateTime.utc(2026, 12, 20, 4, 45, 21),
    resolveHost: resolveHost ?? (host) async => InternetAddress.loopbackIPv4,
    sendMessage: sendMessage ?? (host, port, message) async {},
  );
  addTearDown(runner.dispose);
  return runner;
}

HardwareRunner _buildHardwareRunner({
  HardwareMessageBuilder? messageBuilder,
  MessageSender? sendMessage,
}) {
  final runner = HardwareRunner(
    messageBuilder:
        messageBuilder ??
        (config) => buildHardwareMessage(_fixedHardware, config.options),
    resolveHost: (host) async => InternetAddress.loopbackIPv4,
    sendMessage: sendMessage ?? (host, port, message) async {},
  );
  addTearDown(runner.dispose);
  return runner;
}

NetworkRunner _buildNetworkRunner({
  NetworkMessageBuilder? messageBuilder,
  MessageSender? sendMessage,
}) {
  final runner = NetworkRunner(
    messageBuilder:
        messageBuilder ??
        (config) => buildNetworkMessage(_fixedNetwork, config.options),
    resolveHost: (host) async => InternetAddress.loopbackIPv4,
    sendMessage: sendMessage ?? (host, port, message) async {},
  );
  addTearDown(runner.dispose);
  return runner;
}

Future<void> _pumpApp(
  WidgetTester tester,
  ClockRunner runner, {
  HardwareRunner? hardwareRunner,
  HardwareSource? hardwareSource,
  NetworkRunner? networkRunner,
  NetworkSource? networkSource,
  LocationSource? locationSource,
  MessageSender? locationOscSender,
  ExternalLinkOpener? openExternalLink,
  Future<void> Function(String text)? copyToClipboard,
  UpdateService? updateService,
  SettingsExportPathPicker? pickSettingsExportPath,
  SettingsImportPathPicker? pickSettingsImportPath,
  TranslationService? translationService,
  MessageSender? translationOscSender,
  SettingsStore? settingsStore,
}) async {
  tester.view.physicalSize = const Size(1200, 860);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    VrcClockApp(
      runner: runner,
      hardwareRunner: hardwareRunner ?? _buildHardwareRunner(),
      hardwareSource: hardwareSource ?? _FakeHardwareSource(_fixedHardware),
      networkRunner: networkRunner ?? _buildNetworkRunner(),
      networkSource: networkSource ?? _FakeNetworkSource(_fixedNetwork),
      locationSource: locationSource ?? _FakeLocationSource(_fixedLocation),
      locationOscSender: locationOscSender,
      openExternalLink: openExternalLink,
      copyToClipboard: copyToClipboard,
      updateService: updateService,
      pickSettingsExportPath: pickSettingsExportPath,
      pickSettingsImportPath: pickSettingsImportPath,
      translationService: translationService ?? _FakeTranslationService(),
      translationOscSender: translationOscSender,
      enableFloatingBridge: false,
      enableVrHud: false,
      settingsStore: settingsStore ?? _MemorySettingsStore(),
    ),
  );
  await tester.pump();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

String _preview(WidgetTester tester) {
  return tester
      .widget<SelectableText>(find.byKey(const Key('message-preview')))
      .data!;
}

String _hero(WidgetTester tester) {
  return tester.widget<Text>(find.byKey(const Key('hero-clock'))).data!;
}

String _hardwarePreview(WidgetTester tester) {
  return tester
      .widget<SelectableText>(find.byKey(const Key('hardware-message-preview')))
      .data!;
}

String _networkPreview(WidgetTester tester) {
  return tester
      .widget<SelectableText>(find.byKey(const Key('network-message-preview')))
      .data!;
}

String _locationPreview(WidgetTester tester) {
  return tester
      .widget<SelectableText>(find.byKey(const Key('location-message-preview')))
      .data!;
}

HardwareSnapshot _hardwareWithCpu(double cpuUsage) {
  return HardwareSnapshot(
    cpuName: _fixedHardware.cpuName,
    gpuName: _fixedHardware.gpuName,
    logicalProcessors: _fixedHardware.logicalProcessors,
    cpuUsagePercent: cpuUsage,
    cpuFrequencyMhz: _fixedHardware.cpuFrequencyMhz,
    gpuUsagePercent: _fixedHardware.gpuUsagePercent,
    gpuMemoryUsedBytes: _fixedHardware.gpuMemoryUsedBytes,
    gpuMemoryTotalBytes: _fixedHardware.gpuMemoryTotalBytes,
    gpuMemoryShared: _fixedHardware.gpuMemoryShared,
    memoryUsedBytes: _fixedHardware.memoryUsedBytes,
    memoryTotalBytes: _fixedHardware.memoryTotalBytes,
    diskUsedBytes: _fixedHardware.diskUsedBytes,
    diskTotalBytes: _fixedHardware.diskTotalBytes,
    diskLabel: _fixedHardware.diskLabel,
    uptime: _fixedHardware.uptime,
    sampledAt: _fixedHardware.sampledAt,
  );
}

HardwareSnapshot _hardwareWithTemperature(double? temperature) {
  return HardwareSnapshot(
    cpuName: _fixedHardware.cpuName,
    gpuName: _fixedHardware.gpuName,
    logicalProcessors: _fixedHardware.logicalProcessors,
    cpuUsagePercent: _fixedHardware.cpuUsagePercent,
    cpuFrequencyMhz: _fixedHardware.cpuFrequencyMhz,
    temperatureCelsius: temperature,
    gpuUsagePercent: _fixedHardware.gpuUsagePercent,
    gpuMemoryUsedBytes: _fixedHardware.gpuMemoryUsedBytes,
    gpuMemoryTotalBytes: _fixedHardware.gpuMemoryTotalBytes,
    gpuMemoryShared: _fixedHardware.gpuMemoryShared,
    memoryUsedBytes: _fixedHardware.memoryUsedBytes,
    memoryTotalBytes: _fixedHardware.memoryTotalBytes,
    diskUsedBytes: _fixedHardware.diskUsedBytes,
    diskTotalBytes: _fixedHardware.diskTotalBytes,
    diskLabel: _fixedHardware.diskLabel,
    uptime: _fixedHardware.uptime,
    sampledAt: _fixedHardware.sampledAt,
  );
}

void main() {
  testWidgets('shows the default preview in a clean stopped state', (
    tester,
  ) async {
    final runner = _buildRunner();
    await _pumpApp(tester, runner);

    expect(find.text('VRClocus'), findsOneWidget);
    expect(find.textContaining('把当前时间持续显示'), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(find.text('已停止'), findsOneWidget);
    expect(find.text('开始报时'), findsOneWidget);
    expect(find.text('停止报时'), findsNothing);
    expect(_hero(tester), '12:45:21');
    expect(_preview(tester), '2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21');
    expect(find.text('尚未发送'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('starts, updates on the interval, and stops sending', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 20, 4, 45, 21);
    final sent = <String>[];
    final runner = _buildRunner(
      now: () => now,
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    await _pumpApp(tester, runner);

    await tester.tap(find.byKey(const Key('start-stop-button')));
    await tester.pump();
    await tester.pump();

    expect(sent, <String>['2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21']);
    expect(
      find.descendant(
        of: find.byKey(const Key('status-pill')),
        matching: find.text('运行中'),
      ),
      findsOneWidget,
    );
    expect(find.text('运行中'), findsNWidgets(2));
    expect(find.text('停止报时'), findsOneWidget);
    expect(find.text('开始报时'), findsNothing);
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
      isFalse,
    );
    expect(find.text('停止后可修改'), findsOneWidget);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(sent, hasLength(2));
    expect(sent.last, '2026-12-20 | UTC 04:45:22 | UTC+8 12:45:22');
    expect(_hero(tester), '12:45:22');
    expect(_preview(tester), '2026-12-20 | UTC 04:45:22 | UTC+8 12:45:22');

    await tester.tap(find.byKey(const Key('start-stop-button')));
    await tester.pump();

    expect(find.text('已停止'), findsOneWidget);
    expect(find.text('开始报时'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
      isTrue,
    );

    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(sent, hasLength(2));

    await _unmount(tester);
  });

  testWidgets('toggles display fields and switches to date-only precision', (
    tester,
  ) async {
    final runner = _buildRunner();
    await _pumpApp(tester, runner);

    await tester.tap(find.byKey(const Key('show-utc-switch')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_preview(tester), '2026-12-20 | UTC+8 12:45:21');

    await tester.tap(find.text('日期'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(_hero(tester), '2026-12-20');
    expect(_preview(tester), '2026-12-20');
    final dateSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('show-date-switch')),
    );
    final utcSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('show-utc-switch')),
    );
    expect(dateSwitch.value, isTrue);
    expect(dateSwitch.onChanged, isNull);
    expect(utcSwitch.value, isFalse);
    expect(utcSwitch.onChanged, isNull);
    expect(find.text('仅日期模式只显示日期，UTC 时间字段会自动隐藏。'), findsOneWidget);

    await tester.tap(find.text('分'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_hero(tester), '12:45');
    expect(_preview(tester), '2026-12-20 | UTC+8 12:45');

    await _unmount(tester);
  });

  testWidgets('picks a timezone from the searchable dialog', (tester) async {
    final runner = _buildRunner();
    await _pumpApp(tester, runner);

    await tester.tap(find.byKey(const Key('timezone-selector')));
    await tester.pumpAndSettle();
    expect(find.text('选择主时区'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('timezone-search-field')),
      'Tokyo',
    );
    await tester.pump();
    final option = find.byKey(
      const ValueKey<String>('timezone-option-Asia/Tokyo'),
    );
    expect(option, findsOneWidget);

    await tester.tap(option);
    await tester.pumpAndSettle();

    expect(_preview(tester), '2026-12-20 | UTC 04:45:21 | Asia/Tokyo 13:45:21');
    expect(_hero(tester), '13:45:21');
    expect(find.text('Asia/Tokyo'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('validates OSC port and disables the action until fixed', (
    tester,
  ) async {
    final runner = _buildRunner();
    await _pumpApp(tester, runner);

    await tester.enterText(find.byKey(const Key('port-field')), '70000');
    await tester.pump();

    expect(find.text('端口必须是 1–65535 之间的整数'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('start-stop-button')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('send-once-button')))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const Key('port-field')), '9000');
    await tester.pump();

    expect(find.text('端口必须是 1–65535 之间的整数'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('start-stop-button')))
          .onPressed,
      isNotNull,
    );

    await _unmount(tester);
  });

  testWidgets('send-once updates the count without starting the loop', (
    tester,
  ) async {
    final sent = <String>[];
    final runner = _buildRunner(
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    await _pumpApp(tester, runner);

    await tester.tap(find.byKey(const Key('send-once-button')));
    await tester.pump();
    await tester.pump();

    expect(sent, hasLength(1));
    expect(runner.isRunning, isFalse);
    expect(find.text('已停止'), findsOneWidget);
    expect(find.textContaining('已发送 1 次'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('shows a send error banner and keeps running until stopped', (
    tester,
  ) async {
    final runner = _buildRunner(
      sendMessage: (host, port, message) async {
        throw SocketException('UDP unavailable');
      },
    );
    await _pumpApp(tester, runner);

    await tester.tap(find.byKey(const Key('start-stop-button')));
    await tester.pump();
    await tester.pump();

    expect(find.text('发送失败：UDP unavailable'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('status-pill')),
        matching: find.text('运行中'),
      ),
      findsOneWidget,
    );
    expect(find.text('停止报时'), findsOneWidget);

    await tester.tap(find.byKey(const Key('start-stop-button')));
    await tester.pump();
    expect(find.text('已停止'), findsOneWidget);
    expect(find.text('发送失败：UDP unavailable'), findsNothing);

    await _unmount(tester);
  });

  testWidgets('switches to the hardware entry, previews readings, and sends', (
    tester,
  ) async {
    final source = _FakeHardwareSource(_fixedHardware);
    final sent = <String>[];
    final hardwareRunner = _buildHardwareRunner(
      messageBuilder: (config) =>
          buildHardwareMessage(source.snapshot, config.options),
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    final clockRunner = _buildRunner();
    await _pumpApp(
      tester,
      clockRunner,
      hardwareRunner: hardwareRunner,
      hardwareSource: source,
    );

    expect(find.byKey(const Key('nav-hardware')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-hardware')));
    await tester.pump();

    expect(find.text('硬件'), findsNWidgets(2));
    expect(find.text('开始发送'), findsOneWidget);
    expect(find.text('尚未发送'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('hardware-cpu-hero'))).data,
      '12%',
    );
    expect(
      _hardwarePreview(tester),
      'CPU 12%\n'
      'CPU 2.40GHz\n'
      'GPU 38% | VRAM 50% (4.0/8.0GB)\n'
      'RAM 50% (8.0/16.0GB)\n'
      'C: 50% (100/200GB)\n'
      'CPU: Test CPU\n'
      'GPU: Test GPU',
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('hardware-multiline-switch')),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('hardware-option-names')));
    await tester.pump();
    const usageOnly =
        'CPU 12%\nCPU 2.40GHz\nGPU 38% | VRAM 50% (4.0/8.0GB)\n'
        'RAM 50% (8.0/16.0GB)\nC: 50% (100/200GB)';
    expect(_hardwarePreview(tester), usageOnly);

    await tester.tap(find.byKey(const Key('hardware-start-stop-button')));
    await tester.pump();
    await tester.pump();
    expect(sent, <String>[usageOnly]);
    expect(hardwareRunner.isRunning, isTrue);
    expect(
      find.descendant(
        of: find.byKey(const Key('status-pill')),
        matching: find.text('运行中'),
      ),
      findsOneWidget,
    );
    expect(find.text('停止发送'), findsOneWidget);

    source.snapshot = _hardwareWithCpu(37.6);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('hardware-cpu-hero'))).data,
      '38%',
    );

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(sent, hasLength(2));
    expect(sent.last, startsWith('CPU 38%\n'));

    await tester.tap(find.byKey(const Key('hardware-start-stop-button')));
    await tester.pump();
    expect(hardwareRunner.isRunning, isFalse);
    expect(find.text('停止发送'), findsNothing);
    expect(find.text('开始发送'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets(
    'validates hardware options and does not run two senders at once',
    (tester) async {
      final hardwareSent = <String>[];
      final hardwareRunner = _buildHardwareRunner(
        sendMessage: (host, port, message) async {
          hardwareSent.add(message);
        },
      );
      final clockRunner = _buildRunner();
      await _pumpApp(tester, clockRunner, hardwareRunner: hardwareRunner);

      await tester.tap(find.byKey(const Key('start-stop-button')));
      await tester.pump();
      await tester.pump();
      expect(clockRunner.isRunning, isTrue);

      await tester.tap(find.byKey(const Key('nav-hardware')));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
        isFalse,
      );

      await tester.tap(find.byKey(const Key('hardware-start-stop-button')));
      await tester.pump();
      await tester.pump();
      expect(clockRunner.isRunning, isFalse);
      expect(hardwareRunner.isRunning, isTrue);
      expect(hardwareSent, hasLength(1));

      await tester.tap(find.byKey(const Key('hardware-start-stop-button')));
      await tester.pump();
      expect(hardwareRunner.isRunning, isFalse);
      expect(
        tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
        isTrue,
      );

      for (final key in <String>[
        'hardware-option-cpu',
        'hardware-option-cpu-frequency',
        'hardware-option-temperature',
        'hardware-option-gpu',
        'hardware-option-vram',
        'hardware-option-memory',
        'hardware-option-disk',
        'hardware-option-names',
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
      }
      expect(find.text('请至少选择一项要显示的内容。'), findsNWidgets(2));
      expect(_hardwarePreview(tester), '—');
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('hardware-start-stop-button')),
            )
            .onPressed,
        isNull,
      );

      await _unmount(tester);
    },
  );

  testWidgets(
    'supports multiline hardware messages and custom format options',
    (tester) async {
      final runner = _buildRunner();
      await _pumpApp(tester, runner);

      await tester.tap(find.byKey(const Key('nav-hardware')));
      await tester.pump();

      final multilineSwitch = find.byKey(
        const Key('hardware-multiline-switch'),
      );
      await tester.ensureVisible(multilineSwitch);
      await tester.pump();
      expect(tester.widget<SwitchListTile>(multilineSwitch).value, isTrue);
      await tester.tap(multilineSwitch);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<SwitchListTile>(multilineSwitch).value, isFalse);
      expect(
        _hardwarePreview(tester),
        'CPU 12% | 2.40GHz | GPU 38% | VRAM 50% (4.0/8.0GB) | '
        'RAM 50% (8.0/16.0GB) | C: 50% (100/200GB) | '
        'CPU: Test CPU | GPU: Test GPU',
      );
      await tester.tap(multilineSwitch);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<SwitchListTile>(multilineSwitch).value, isTrue);
      expect(
        _hardwarePreview(tester),
        'CPU 12%\n'
        'CPU 2.40GHz\n'
        'GPU 38% | VRAM 50% (4.0/8.0GB)\n'
        'RAM 50% (8.0/16.0GB)\n'
        'C: 50% (100/200GB)\n'
        'CPU: Test CPU\n'
        'GPU: Test GPU',
      );

      final prefixField = find.byKey(const Key('hardware-prefix-field'));
      await tester.ensureVisible(prefixField);
      await tester.pump();
      await tester.enterText(prefixField, '[PC]');
      await tester.enterText(
        find.byKey(const Key('hardware-suffix-field')),
        '#VR',
      );
      await tester.pump();
      expect(
        _hardwarePreview(tester),
        '[PC] CPU 12%\n'
        'CPU 2.40GHz\n'
        'GPU 38% | VRAM 50% (4.0/8.0GB)\n'
        'RAM 50% (8.0/16.0GB)\n'
        'C: 50% (100/200GB)\n'
        'CPU: Test CPU\n'
        'GPU: Test GPU #VR',
      );

      for (final key in <String>[
        'hardware-option-threads',
        'hardware-option-uptime',
      ]) {
        final finder = find.byKey(Key(key));
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump();
      }
      final lines = _hardwarePreview(tester).split('\n');
      expect(lines.length, lessThanOrEqualTo(9));
      expect(lines, contains('Threads 8'));
      expect(lines, contains('Uptime 2h 0m'));
      expect(lines.last, startsWith('GPU'));
      expect(_hardwarePreview(tester), endsWith('#VR'));

      final memoryDetail = find.byKey(
        const Key('hardware-option-memory-detail'),
      );
      await tester.ensureVisible(memoryDetail);
      await tester.pump();
      await tester.tap(memoryDetail);
      await tester.pump();
      expect(_hardwarePreview(tester), isNot(contains('(8.0/16.0GB)')));
      expect(_hardwarePreview(tester), contains('RAM 50%\n'));

      await _unmount(tester);
    },
  );

  testWidgets('restores saved hardware settings after the app is recreated', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    final firstRunner = _buildRunner();
    await _pumpApp(tester, firstRunner, settingsStore: store);

    await tester.tap(find.text('分'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_hero(tester), '12:45');

    await tester.tap(find.byKey(const Key('nav-hardware')));
    await tester.pump();

    final multilineSwitch = find.byKey(const Key('hardware-multiline-switch'));
    await tester.ensureVisible(multilineSwitch);
    await tester.pump();
    await tester.tap(multilineSwitch);
    await tester.pump(const Duration(milliseconds: 300));

    final uptime = find.byKey(const Key('hardware-option-uptime'));
    await tester.ensureVisible(uptime);
    await tester.pump();
    await tester.tap(uptime);
    await tester.pump();

    final prefixField = find.byKey(const Key('hardware-prefix-field'));
    await tester.ensureVisible(prefixField);
    await tester.pump();
    await tester.enterText(prefixField, '[PC]');
    await tester.enterText(
      find.byKey(const Key('hardware-suffix-field')),
      '#VR',
    );
    await tester.pump();

    expect(store.value, isNotNull);
    expect(store.value!.mode, 'hardware');
    expect(store.value!.precision, 'minute');
    expect(store.value!.hardwareMultiline, isFalse);
    expect(store.value!.hardwareShowUptime, isTrue);
    expect(store.value!.hardwarePrefix, '[PC]');
    expect(store.value!.hardwareSuffix, '#VR');

    await _unmount(tester);
    final secondRunner = _buildRunner();
    await _pumpApp(tester, secondRunner, settingsStore: store);

    expect(find.byKey(const Key('hardware-message-preview')), findsOneWidget);
    expect(find.text('硬件'), findsNWidgets(2));
    expect(tester.widget<SwitchListTile>(multilineSwitch).value, isFalse);
    expect(tester.widget<TextField>(prefixField).controller!.text, '[PC]');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('hardware-suffix-field')))
          .controller!
          .text,
      '#VR',
    );
    final restoredPreview = _hardwarePreview(tester);
    expect(
      restoredPreview,
      startsWith(
        '[PC] CPU 12% | 2.40GHz | GPU 38% | VRAM 50% (4.0/8.0GB) | '
        'RAM 50% (8.0/16.0GB) | C: 50% (100/200GB) | '
        'Uptime 2h 0m | CPU: Test CPU',
      ),
    );
    expect(restoredPreview, endsWith('#VR'));
    expect(restoredPreview.length, lessThanOrEqualTo(144));

    await tester.tap(find.byKey(const Key('nav-clock')));
    await tester.pump();
    expect(_preview(tester), '2026-12-20 | UTC 04:45 | UTC+8 12:45');
    expect(_hero(tester), '12:45');

    await _unmount(tester);
  });

  testWidgets('shows the temperature tile and toggles it in the message', (
    tester,
  ) async {
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      hardwareSource: _FakeHardwareSource(_hardwareWithTemperature(56.7)),
    );
    await tester.tap(find.byKey(const Key('nav-hardware')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('hardware-temperature-tile')), findsOneWidget);
    expect(find.text('57°C'), findsOneWidget);
    expect(
      _hardwarePreview(tester),
      startsWith('CPU 12% | Temp 57C\nCPU 2.40GHz\n'),
    );

    final toggle = find.byKey(const Key('hardware-option-temperature'));
    await tester.ensureVisible(toggle);
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    expect(_hardwarePreview(tester), isNot(contains('Temp 57C')));

    await _unmount(tester);
  });

  testWidgets('network page previews network status and sends messages', (
    tester,
  ) async {
    final sent = <String>[];
    final source = _FakeNetworkSource(_fixedNetwork);
    final networkRunner = _buildNetworkRunner(
      sendMessage: (host, port, message) async {
        sent.add(message);
      },
    );
    final clockRunner = _buildRunner();
    await _pumpApp(
      tester,
      clockRunner,
      networkRunner: networkRunner,
      networkSource: source,
    );

    expect(find.byKey(const Key('nav-network')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-network')));
    await tester.pump();
    await tester.pump();

    expect(find.text('网络'), findsNWidgets(2));
    expect(
      tester
          .widget<Text>(find.byKey(const Key('network-vrchat-ping-hero')))
          .data,
      '321ms',
    );
    expect(find.text('18ms'), findsOneWidget);
    expect(find.text('目标 223.5.5.5'), findsOneWidget);
    const expected =
        'VRChat 321ms\nPing 18ms\nDown 5.00Mbps\nUp 1.00Mbps\n'
        'IP 192.168.1.50\nAdapter Test Wi-Fi';
    expect(_networkPreview(tester), expected);
    expect(source.lastTarget, '223.5.5.5');
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('network-multiline-switch')),
          )
          .value,
      isTrue,
    );

    final startStop = find.byKey(const Key('network-start-stop-button'));
    await tester.ensureVisible(startStop);
    await tester.pump();
    await tester.tap(startStop);
    await tester.pump();
    await tester.pump();
    expect(sent, <String>[expected]);
    expect(networkRunner.isRunning, isTrue);
    expect(
      find.descendant(
        of: find.byKey(const Key('status-pill')),
        matching: find.text('运行中'),
      ),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(sent, hasLength(2));

    await tester.ensureVisible(startStop);
    await tester.pump();
    await tester.tap(startStop);
    await tester.pump();
    expect(networkRunner.isRunning, isFalse);
    expect(find.text('开始发送'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('network sender runs exclusively and validates display options', (
    tester,
  ) async {
    final networkRunner = _buildNetworkRunner();
    final clockRunner = _buildRunner();
    await _pumpApp(tester, clockRunner, networkRunner: networkRunner);

    await tester.tap(find.byKey(const Key('start-stop-button')));
    await tester.pump();
    await tester.pump();
    expect(clockRunner.isRunning, isTrue);

    await tester.tap(find.byKey(const Key('nav-network')));
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
      isFalse,
    );

    final startStop = find.byKey(const Key('network-start-stop-button'));
    await tester.ensureVisible(startStop);
    await tester.pump();
    await tester.tap(startStop);
    await tester.pump();
    await tester.pump();
    expect(clockRunner.isRunning, isFalse);
    expect(networkRunner.isRunning, isTrue);

    await tester.ensureVisible(startStop);
    await tester.pump();
    await tester.tap(startStop);
    await tester.pump();
    expect(networkRunner.isRunning, isFalse);
    expect(
      tester.widget<TextField>(find.byKey(const Key('host-field'))).enabled,
      isTrue,
    );

    for (final key in <String>[
      'network-option-status',
      'network-option-ping',
      'network-option-download',
      'network-option-upload',
      'network-option-ip',
      'network-option-adapter',
    ]) {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
    }
    expect(find.text('请至少选择一项要显示的内容。'), findsNWidgets(2));
    expect(_networkPreview(tester), '—');
    expect(tester.widget<FilledButton>(startStop).onPressed, isNull);

    await _unmount(tester);
  });

  testWidgets('network target, format, and affixes persist across restart', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    final source = _FakeNetworkSource(_fixedNetwork);
    final firstRunner = _buildRunner();
    await _pumpApp(
      tester,
      firstRunner,
      networkSource: source,
      settingsStore: store,
    );

    await tester.tap(find.byKey(const Key('nav-network')));
    await tester.pump();
    await tester.pump();

    final multiline = find.byKey(const Key('network-multiline-switch'));
    await tester.ensureVisible(multiline);
    await tester.pump();
    await tester.tap(multiline);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      _networkPreview(tester),
      'VRChat 321ms | Ping 18ms | Down 5.00Mbps | Up 1.00Mbps | '
      'IP 192.168.1.50 | Adapter Test Wi-Fi',
    );

    final target = find.byKey(const Key('network-target-field'));
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.enterText(target, '999.1.1.1');
    await tester.pump();
    expect(find.text('检测目标必须是有效的 IPv4 地址'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('network-start-stop-button')),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(target, '1.1.1.1');
    await tester.pump();
    await tester.pump();
    expect(find.text('检测目标必须是有效的 IPv4 地址'), findsNothing);
    expect(source.lastTarget, '1.1.1.1');

    final prefix = find.byKey(const Key('network-prefix-field'));
    await tester.ensureVisible(prefix);
    await tester.pump();
    await tester.enterText(prefix, '[NET]');
    await tester.enterText(find.byKey(const Key('network-suffix-field')), '#N');
    await tester.pump();
    expect(store.value, isNotNull);
    expect(store.value!.mode, 'network');
    expect(store.value!.networkMultiline, isFalse);
    expect(store.value!.networkPingTarget, '1.1.1.1');
    expect(store.value!.networkPrefix, '[NET]');
    expect(store.value!.networkSuffix, '#N');
    expect(
      _networkPreview(tester),
      '[NET] VRChat 321ms | Ping 18ms | Down 5.00Mbps | Up 1.00Mbps | '
      'IP 192.168.1.50 | Adapter Test Wi-Fi #N',
    );

    await _unmount(tester);
    final secondRunner = _buildRunner();
    await _pumpApp(tester, secondRunner, settingsStore: store);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('network-message-preview')), findsOneWidget);
    expect(find.text('网络'), findsNWidgets(2));
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('network-multiline-switch')),
          )
          .value,
      isFalse,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('network-target-field')))
          .controller!
          .text,
      '1.1.1.1',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('network-prefix-field')))
          .controller!
          .text,
      '[NET]',
    );
    expect(
      _networkPreview(tester),
      '[NET] VRChat 321ms | Ping 18ms | Down 5.00Mbps | Up 1.00Mbps | '
      'IP 192.168.1.50 | Adapter Test Wi-Fi #N',
    );

    await _unmount(tester);
  });

  testWidgets('location page reads, rounds, toggles display, and sends', (
    tester,
  ) async {
    final source = _FakeLocationSource(_fixedLocation);
    final sent = <String>[];
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      locationSource: source,
      locationOscSender: (host, port, message) async {
        sent.add(message);
      },
    );

    await tester.tap(find.byKey(const Key('nav-location')));
    await tester.pump();
    expect(_locationPreview(tester), '—');

    final readButton = find.byKey(const Key('location-read-button'));
    await tester.ensureVisible(readButton);
    await tester.pump();
    await tester.tap(readButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(source.calls, 1);
    expect(find.text('31.2305°N, 121.4737°E'), findsWidgets);
    expect(_locationPreview(tester), 'Loc 31.2305°N, 121.4737°E (±25m)');

    final decimals = find.byKey(const Key('location-decimals-dropdown'));
    await tester.ensureVisible(decimals);
    await tester.pump();
    await tester.tap(decimals);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('2 位小数').last);
    await tester.pumpAndSettle();
    expect(_locationPreview(tester), 'Loc 31.23°N, 121.47°E (±25m)');

    final multiline = find.byKey(const Key('location-multiline-switch'));
    await tester.ensureVisible(multiline);
    await tester.pump();
    await tester.tap(multiline);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      _locationPreview(tester),
      'Lat 31.23°N\nLon 121.47°E\nAccuracy ±25m',
    );

    final accuracy = find.byKey(const Key('location-accuracy-switch'));
    await tester.ensureVisible(accuracy);
    await tester.pump();
    await tester.tap(accuracy);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_locationPreview(tester), 'Lat 31.23°N\nLon 121.47°E');

    final sendOnce = find.byKey(const Key('location-send-once-button'));
    await tester.ensureVisible(sendOnce);
    await tester.pump();
    await tester.tap(sendOnce);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(sent, <String>['Lat 31.23°N\nLon 121.47°E']);
    expect(source.calls, 2);
    expect(find.textContaining('已发送 1 次'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets(
    'location manual source validates coordinates and reads offline',
    (tester) async {
      final store = _MemorySettingsStore();
      final source = _FakeLocationSource(_fixedLocation);
      final runner = _buildRunner();
      await _pumpApp(
        tester,
        runner,
        locationSource: source,
        settingsStore: store,
      );
      await tester.tap(find.byKey(const Key('nav-location')));
      await tester.pump();

      final manual = find.byKey(const Key('location-source-manual'));
      await tester.ensureVisible(manual);
      await tester.pump();
      await tester.tap(manual);
      await tester.pump();
      expect(
        find.byKey(const Key('location-manual-latitude-field')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('location-manual-latitude-field')),
        '91',
      );
      await tester.enterText(
        find.byKey(const Key('location-manual-longitude-field')),
        '0',
      );
      await tester.pump();
      expect(find.textContaining('纬度必须在 -90～90'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('location-manual-latitude-field')),
        '31.2304',
      );
      await tester.enterText(
        find.byKey(const Key('location-manual-longitude-field')),
        '121.4737',
      );
      await tester.pump();
      expect(find.textContaining('纬度必须在 -90～90'), findsNothing);

      final readButton = find.byKey(const Key('location-read-button'));
      await tester.ensureVisible(readButton);
      await tester.pump();
      await tester.tap(readButton);
      await tester.pump();
      expect(source.calls, 0);
      expect(find.text('31.2304°N, 121.4737°E'), findsWidgets);
      expect(_locationPreview(tester), 'Loc 31.2304°N, 121.4737°E');
      expect(store.value!.locationUseManual, isTrue);
      expect(store.value!.locationManualLatitude, '31.2304');
      expect(store.value!.locationManualLongitude, '121.4737');

      await _unmount(tester);
    },
  );

  testWidgets('in-app translation dialog translates and sends via OSC', (
    tester,
  ) async {
    final service = _FakeTranslationService(
      handler: (text, target) async =>
          target == TranslationTarget.japanese ? 'こんにちは世界' : 'Hello world',
    );
    final sent = <String>[];
    final ports = <int>[];
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      translationService: service,
      translationOscSender: (host, port, message) async {
        sent.add(message);
        ports.add(port);
      },
    );

    await tester.tap(find.byKey(const Key('nav-translate')));
    await tester.pump();
    expect(find.byKey(const Key('open-floating-card-button')), findsOneWidget);
    final openDialog = find.byKey(const Key('open-translation-dialog-button'));
    await tester.ensureVisible(openDialog);
    await tester.pump();
    await tester.tap(openDialog);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation-input-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('translation-input-field')),
      '你好世界',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('translate-send-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(service.calls, 1);
    expect(service.lastText, '你好世界');
    expect(service.lastConfig?.provider, TranslationProvider.google);
    expect(service.lastConfig?.target, TranslationTarget.english);
    expect(sent, <String>['Hello world']);
    expect(ports, <int>[9000]);
    expect(
      tester
          .widget<SelectableText>(
            find.byKey(const Key('translation-result-preview')),
          )
          .data,
      'Hello world',
    );
    expect(find.text('已翻译并发送到 VRChat。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('translation-dialog-target-ja')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('translate-only-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.calls, 2);
    expect(service.lastConfig?.target, TranslationTarget.japanese);
    expect(sent, hasLength(1));
    expect(
      tester
          .widget<SelectableText>(
            find.byKey(const Key('translation-result-preview')),
          )
          .data,
      'こんにちは世界',
    );
    expect(find.text('翻译完成。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('translate-send-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.calls, 2);
    expect(sent, <String>['Hello world', 'こんにちは世界']);
    expect(find.text('已翻译并发送到 VRChat。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('translate-close-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation-input-field')), findsNothing);

    await _unmount(tester);
  });

  testWidgets('translation provider settings prefill, apply, and persist', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    final service = _FakeTranslationService(
      modelHandler: (config) async => const <String>[
        'deepseek-chat',
        'deepseek-reasoner',
        'deepseek-custom',
      ],
    );
    final firstRunner = _buildRunner();
    await _pumpApp(
      tester,
      firstRunner,
      translationService: service,
      settingsStore: store,
    );

    await tester.tap(find.byKey(const Key('nav-translate')));
    await tester.pump();
    final providerDropdown = find.byKey(
      const Key('translation-provider-dropdown'),
    );
    await tester.ensureVisible(providerDropdown);
    await tester.pump();
    await tester.tap(providerDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('translation-api-key-field')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-api-url-field')))
          .controller!
          .text,
      'https://api.deepseek.com/chat/completions',
    );
    expect(find.byKey(const Key('translation-model-dropdown')), findsOneWidget);
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const Key('translation-model-dropdown')),
          )
          .value,
      'deepseek-chat',
    );
    await tester.enterText(
      find.byKey(const Key('translation-api-key-field')),
      'sk-deepseek-test',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(service.fetchModelCalls, greaterThan(0));
    expect(service.lastFetchConfig?.apiKey, 'sk-deepseek-test');

    final modelDropdown = find.byKey(const Key('translation-model-dropdown'));
    await tester.ensureVisible(modelDropdown);
    await tester.pump();
    await tester.tap(modelDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('deepseek-custom').last);
    await tester.pumpAndSettle();
    expect(store.value!.translationDeepseekModel, 'deepseek-custom');

    final russianTarget = find.byKey(
      const Key('translation-setting-target-ru'),
    );
    await tester.ensureVisible(russianTarget);
    await tester.pump();
    await tester.tap(russianTarget);
    await tester.pump();
    expect(store.value!.translationProvider, 'deepseek');
    expect(store.value!.translationDeepseekKey, 'sk-deepseek-test');
    expect(store.value!.translationTarget, 'russian');

    final openDialog = find.byKey(const Key('open-translation-dialog-button'));
    await tester.ensureVisible(openDialog);
    await tester.pump();
    await tester.tap(openDialog);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('translation-input-field')),
      '你好',
    );
    await tester.tap(find.byKey(const Key('translate-only-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.lastConfig?.provider, TranslationProvider.deepseek);
    expect(service.lastConfig?.target, TranslationTarget.russian);
    expect(service.lastConfig?.apiKey, 'sk-deepseek-test');
    expect(
      service.lastConfig?.apiUrl,
      'https://api.deepseek.com/chat/completions',
    );
    expect(service.lastConfig?.model, 'deepseek-custom');

    await tester.tap(find.byKey(const Key('translate-close-button')));
    await tester.pumpAndSettle();
    await _unmount(tester);

    final secondRunner = _buildRunner();
    await _pumpApp(
      tester,
      secondRunner,
      translationService: service,
      settingsStore: store,
    );
    expect(
      find.byKey(const Key('translation-provider-dropdown')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<DropdownButton<TranslationProvider>>(
            find.byKey(const Key('translation-provider-dropdown')),
          )
          .value,
      TranslationProvider.deepseek,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-api-key-field')))
          .controller!
          .text,
      'sk-deepseek-test',
    );
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const Key('translation-model-dropdown')),
          )
          .value,
      'deepseek-custom',
    );
    expect(find.text('中文 → 俄语'), findsOneWidget);

    await _unmount(tester);
  });

  testWidgets('pins Simplified Chinese locale for action button labels', (
    tester,
  ) async {
    final runner = _buildRunner();
    await _pumpApp(tester, runner);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('zh', 'CN'));

    await tester.tap(find.byKey(const Key('nav-hardware')));
    await tester.pump();
    final startLabel = find.text('开始发送');
    final sendOnceLabel = find.text('立即发送');
    expect(startLabel, findsOneWidget);
    expect(sendOnceLabel, findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(startLabel)),
      const Locale('zh', 'CN'),
    );
    expect(
      DefaultTextStyle.of(tester.element(startLabel)).style.fontFamilyFallback,
      contains('Microsoft YaHei UI'),
    );
    expect(tester.widget<Text>(startLabel).data, '开始发送');
    expect(tester.widget<Text>(sendOnceLabel).data, '立即发送');

    await _unmount(tester);
  });

  testWidgets('Other AI starts empty and uses manually entered settings', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    final service = _FakeTranslationService();
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      translationService: service,
      settingsStore: store,
    );
    await tester.tap(find.byKey(const Key('nav-translate')));
    await tester.pump();

    final providerDropdown = find.byKey(
      const Key('translation-provider-dropdown'),
    );
    await tester.ensureVisible(providerDropdown);
    await tester.pump();
    await tester.tap(providerDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('其他AI').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-api-key-field')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-api-url-field')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-model-field')))
          .controller!
          .text,
      isEmpty,
    );

    await tester.enterText(
      find.byKey(const Key('translation-api-key-field')),
      'other-key',
    );
    await tester.enterText(
      find.byKey(const Key('translation-api-url-field')),
      'https://example.test/v1/chat/completions',
    );
    await tester.enterText(
      find.byKey(const Key('translation-model-field')),
      'my-model',
    );
    await tester.pump();
    expect(store.value!.translationProvider, 'other');
    expect(store.value!.translationOtherKey, 'other-key');
    expect(
      store.value!.translationOtherUrl,
      'https://example.test/v1/chat/completions',
    );
    expect(store.value!.translationOtherModel, 'my-model');
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(service.fetchModelCalls, greaterThan(0));
    expect(
      service.lastFetchConfig?.apiUrl,
      'https://example.test/v1/chat/completions',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-model-field')))
          .controller!
          .text,
      'my-model',
    );

    final openDialog = find.byKey(const Key('open-translation-dialog-button'));
    await tester.ensureVisible(openDialog);
    await tester.pump();
    await tester.tap(openDialog);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('translation-input-field')),
      '你好',
    );
    await tester.tap(find.byKey(const Key('translate-only-button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.lastConfig?.provider, TranslationProvider.other);
    expect(service.lastConfig?.apiKey, 'other-key');
    expect(
      service.lastConfig?.apiUrl,
      'https://example.test/v1/chat/completions',
    );
    expect(service.lastConfig?.model, 'my-model');
    expect(service.fetchModelCalls, greaterThan(0));

    await _unmount(tester);
  });

  testWidgets('about page shows credits, license, and handles links', (
    tester,
  ) async {
    final opened = <String>[];
    final copied = <String>[];
    final store = _MemorySettingsStore();
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      settingsStore: store,
      openExternalLink: (url) async {
        opened.add(url);
      },
      copyToClipboard: (text) async {
        copied.add(text);
      },
    );

    await tester.tap(find.byKey(const Key('nav-about')));
    await tester.pump();
    expect(find.text('Zavier(无线电喵，BA3RZL)'), findsOneWidget);
    expect(find.text('Copyright © Zavier(无线电喵，BA3RZL)'), findsOneWidget);
    expect(find.text('CC BY-NC 4.0'), findsOneWidget);
    expect(find.textContaining('完全免费的开源桌面工具'), findsOneWidget);
    expect(
      tester
          .widget<SelectableText>(find.byKey(const Key('about-github-url')))
          .data,
      'https://github.com/tomatoOyster/VRClocus',
    );
    expect(
      tester
          .widget<SelectableText>(find.byKey(const Key('about-website-url')))
          .data,
      'https://hfsdr.cn',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('about-version'))).data,
      startsWith('当前版本：v'),
    );
    expect(store.value!.mode, 'about');

    final openGithub = find.byKey(const Key('about-open-github'));
    await tester.ensureVisible(openGithub);
    await tester.pump();
    await tester.tap(openGithub);
    await tester.pump();
    expect(opened, <String>['https://github.com/tomatoOyster/VRClocus']);

    final copyWebsite = find.byKey(const Key('about-copy-website'));
    await tester.ensureVisible(copyWebsite);
    await tester.pump();
    await tester.tap(copyWebsite);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(copied, <String>['https://hfsdr.cn']);
    expect(find.text('已复制 官网 链接'), findsOneWidget);

    final openLicense = find.byKey(const Key('about-open-license'));
    await tester.ensureVisible(openLicense);
    await tester.pump();
    await tester.tap(openLicense);
    await tester.pump();
    expect(opened.last, 'https://creativecommons.org/licenses/by-nc/4.0/');

    await _unmount(tester);
  });

  testWidgets('settings page checks GitHub release and shows details', (
    tester,
  ) async {
    final opened = <String>[];
    const releaseUrl =
        'https://github.com/tomatoOyster/VRClocus/releases/tag/v1.1.0';
    final updateService = UpdateService(
      currentVersion: '1.0.0',
      httpRequest: (uri, headers) async => (
        statusCode: 200,
        body: jsonEncode(<String, Object?>{
          'tag_name': 'v1.1.0',
          'name': 'VRClocus V1.1.0',
          'body': '## 更新内容\n- 更新的中文内容',
          'html_url': releaseUrl,
          'published_at': '2026-12-27T08:00:00Z',
          'prerelease': false,
          'draft': false,
        }),
      ),
    );
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      updateService: updateService,
      openExternalLink: (url) async {
        opened.add(url);
      },
    );
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();
    expect(find.byKey(const Key('settings-current-version')), findsOneWidget);
    final check = find.byKey(const Key('settings-check-update-button'));
    await tester.ensureVisible(check);
    await tester.pump();
    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('发现新版本：v1.1.0'), findsOneWidget);
    expect(find.byKey(const Key('settings-view-release')), findsOneWidget);

    final view = find.byKey(const Key('settings-view-release'));
    await tester.ensureVisible(view);
    await tester.pump();
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('release-detail-dialog')), findsOneWidget);
    expect(find.textContaining('更新的中文内容'), findsWidgets);
    await tester.tap(find.byKey(const Key('release-detail-close')));
    await tester.pumpAndSettle();

    final download = find.byKey(const Key('settings-download-update'));
    await tester.ensureVisible(download);
    await tester.pump();
    await tester.tap(download);
    await tester.pump();
    expect(opened, <String>[releaseUrl]);
    await _unmount(tester);
  });

  testWidgets('settings backup exports and imports through path pickers', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('vrclocus-backup-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = FileSettingsStore(
      filePath: '${temp.path}${Platform.pathSeparator}settings.json',
    );
    final exportPath = '${temp.path}${Platform.pathSeparator}export.json';
    final importPath = '${temp.path}${Platform.pathSeparator}import.json';
    File(importPath).writeAsStringSync(
      jsonEncode(<String, Object?>{
        'mode': 'about',
        'clockIntervalValue': '5',
        'hardwareShowGpu': false,
      }),
    );
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      settingsStore: store,
      pickSettingsExportPath: (suggestedName) async => exportPath,
      pickSettingsImportPath: () async => importPath,
    );
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();

    final export = find.byKey(const Key('settings-export-button'));
    await tester.ensureVisible(export);
    await tester.pump();
    await tester.tap(export);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(File(exportPath).existsSync(), isTrue);
    final exported =
        jsonDecode(File(exportPath).readAsStringSync()) as Map<String, dynamic>;
    expect(exported['translationProvider'], 'google');
    expect(exported.containsKey('translationHistory'), isTrue);

    final import = find.byKey(const Key('settings-import-button'));
    await tester.ensureVisible(import);
    await tester.pump();
    await tester.tap(import);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 150));
    expect(store.load().mode, 'about');
    expect(store.load().clockIntervalValue, '5');
    expect(store.load().hardwareShowGpu, isFalse);
    expect(find.text('关于'), findsWidgets);
    await _unmount(tester);
  });

  testWidgets(
    'translation successes record history and favorites are reusable',
    (tester) async {
      final store = _MemorySettingsStore();
      final service = _FakeTranslationService(
        handler: (text, target) async => 'Hello',
      );
      final runner = _buildRunner();
      await _pumpApp(
        tester,
        runner,
        translationService: service,
        settingsStore: store,
      );
      await tester.tap(find.byKey(const Key('nav-translate')));
      await tester.pump();
      final openDialog = find.byKey(
        const Key('open-translation-dialog-button'),
      );
      await tester.ensureVisible(openDialog);
      await tester.pump();
      await tester.tap(openDialog);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('translation-input-field')),
        '你好',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('translate-only-button')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(store.value!.translationHistory, hasLength(1));
      final entry = store.value!.translationHistory.single;
      expect(entry.sourceText, '你好');
      expect(entry.translatedText, 'Hello');
      expect(entry.favorite, isFalse);
      await tester.tap(find.byKey(const Key('translate-close-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav-settings')));
      await tester.pump();
      expect(find.textContaining('共 1 条记录，其中 0 条收藏'), findsOneWidget);
      final openHistory = find.byKey(const Key('settings-open-history-button'));
      await tester.ensureVisible(openHistory);
      await tester.pump();
      await tester.tap(openHistory);
      await tester.pumpAndSettle();
      expect(find.text('翻译历史与常用语'), findsWidgets);
      await tester.tap(find.byKey(Key('history-favorite-${entry.id}')));
      await tester.pump();
      expect(store.value!.translationHistory.single.favorite, isTrue);
      await tester.tap(find.byKey(const Key('history-close-button')));
      await tester.pumpAndSettle();
      expect(find.text('只看常用语 (1)'), findsOneWidget);

      final openFavorites = find.byKey(
        const Key('settings-open-favorites-button'),
      );
      await tester.ensureVisible(openFavorites);
      await tester.pump();
      await tester.tap(openFavorites);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('history-use-${entry.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('translation-input-field')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('translation-input-field')))
            .controller!
            .text,
        '你好',
      );
      await tester.tap(find.byKey(const Key('translate-close-button')));
      await tester.pumpAndSettle();
      await _unmount(tester);
    },
  );

  testWidgets(
    'custom translation system prompt persists, applies, and resets',
    (tester) async {
      final store = _MemorySettingsStore();
      final service = _FakeTranslationService();
      final runner = _buildRunner();
      await _pumpApp(
        tester,
        runner,
        translationService: service,
        settingsStore: store,
      );
      await tester.tap(find.byKey(const Key('nav-translate')));
      await tester.pump();
      final promptField = find.byKey(
        const Key('translation-system-prompt-field'),
      );
      await tester.ensureVisible(promptField);
      await tester.pump();
      await tester.enterText(promptField, '自定义指令：翻译成{target}，只输出译文。');
      await tester.pump();
      expect(store.value!.translationSystemPrompt, '自定义指令：翻译成{target}，只输出译文。');

      final openDialog = find.byKey(
        const Key('open-translation-dialog-button'),
      );
      await tester.ensureVisible(openDialog);
      await tester.pump();
      await tester.tap(openDialog);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('translation-input-field')),
        '你好',
      );
      await tester.tap(find.byKey(const Key('translate-only-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(service.lastConfig?.systemPrompt, '自定义指令：翻译成{target}，只输出译文。');
      await tester.tap(find.byKey(const Key('translate-close-button')));
      await tester.pumpAndSettle();

      final resetButton = find.byKey(
        const Key('translation-reset-system-prompt'),
      );
      await tester.ensureVisible(resetButton);
      await tester.pump();
      await tester.tap(resetButton);
      await tester.pump();
      expect(store.value!.translationSystemPrompt, isEmpty);
      expect(tester.widget<TextField>(promptField).controller!.text, isEmpty);
      await _unmount(tester);
    },
  );

  testWidgets('translation dialog supports input count, copy, and clear', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    final copied = <String>[];
    final service = _FakeTranslationService(
      handler: (text, target) async => 'Hello world',
    );
    final runner = _buildRunner();
    await _pumpApp(
      tester,
      runner,
      translationService: service,
      settingsStore: store,
      copyToClipboard: (text) async {
        copied.add(text);
      },
    );
    await tester.tap(find.byKey(const Key('nav-translate')));
    await tester.pump();
    final openDialog = find.byKey(const Key('open-translation-dialog-button'));
    await tester.ensureVisible(openDialog);
    await tester.pump();
    await tester.tap(openDialog);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('translation-clear-input-button')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('translation-input-field')),
      '你好',
    );
    await tester.pump();
    expect(find.text('2/1000 字'), findsOneWidget);
    await tester.tap(find.byKey(const Key('translate-only-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Hello world'), findsOneWidget);
    final copyButton = find.byKey(const Key('translation-copy-result-button'));
    await tester.tap(copyButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(copied, <String>['Hello world']);
    expect(find.text('已复制翻译结果。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('translation-clear-input-button')));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('translation-input-field')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<SelectableText>(
            find.byKey(const Key('translation-result-preview')),
          )
          .data,
      '—',
    );
    expect(find.text('尚未翻译'), findsOneWidget);
    await tester.tap(find.byKey(const Key('translate-close-button')));
    await tester.pumpAndSettle();
    await _unmount(tester);
  });

  testWidgets('VR HUD page previews content and persists display options', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    await _pumpApp(tester, _buildRunner(), settingsStore: store);
    expect(find.byKey(const Key('nav-vr-hud')), findsNothing);
    expect(find.byKey(const Key('nav-live')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();
    final openExperimental = find.byKey(const Key('settings-open-vr-hud'));
    await tester.ensureVisible(openExperimental);
    await tester.pump();
    await tester.tap(openExperimental);
    await tester.pump();
    expect(find.text('VR HUD 预览'), findsOneWidget);
    expect(find.byKey(const Key('vr-hud-preview')), findsOneWidget);
    expect(find.text('未启动'), findsOneWidget);
    expect(find.textContaining('GPU '), findsOneWidget);

    await tester.tap(find.byKey(const Key('vr-hud-show-clock-toggle')));
    await tester.pump();
    expect(store.value!.vrHudShowClock, isFalse);
    await tester.tap(find.byKey(const Key('vr-hud-show-hardware-toggle')));
    await tester.pump();
    expect(store.value!.vrHudShowHardware, isFalse);
    expect(find.textContaining('GPU '), findsNothing);

    final topLeft = find.byKey(const Key('vr-hud-position-top-left'));
    await tester.ensureVisible(topLeft);
    await tester.pump();
    await tester.tap(topLeft);
    await tester.pump();
    expect(store.value!.vrHudPosition, 'top-left');

    await tester.tap(find.byKey(const Key('vr-hud-back-to-settings')));
    await tester.pump();
    expect(find.text('实验性功能'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('Live page configures Bilibili bridge and validates room id', (
    tester,
  ) async {
    final store = _MemorySettingsStore();
    await _pumpApp(tester, _buildRunner(), settingsStore: store);
    await tester.tap(find.byKey(const Key('nav-live')));
    await tester.pump();
    expect(find.text('直播弹幕桥'), findsOneWidget);
    expect(find.byKey(const Key('live-empty-feed')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('live-room-id-field')),
      'https://live.bilibili.com/5440?x=1',
    );
    await tester.pump();
    expect(store.value!.bilibiliRoomId, 'https://live.bilibili.com/5440?x=1');
    await tester.tap(find.byKey(const Key('live-show-danmaku-toggle')));
    await tester.pump();
    expect(store.value!.liveShowDanmaku, isFalse);

    final template = find.byKey(const Key('live-danmaku-template'));
    await tester.ensureVisible(template);
    await tester.pump();
    await tester.enterText(template, '弹幕 {user}：{text}');
    await tester.pump();
    expect(store.value!.liveDanmakuTemplate, '弹幕 {user}：{text}');

    await tester.ensureVisible(find.byKey(const Key('live-room-id-field')));
    await tester.enterText(find.byKey(const Key('live-room-id-field')), 'abc');
    final connect = find.byKey(const Key('live-connect-button'));
    await tester.ensureVisible(connect);
    await tester.pump();
    await tester.tap(connect);
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('live-status-message'))).data,
      contains('请输入正确的哔哩哔哩直播间号'),
    );
    await _unmount(tester);
  });
}
