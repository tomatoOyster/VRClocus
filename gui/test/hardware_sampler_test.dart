import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/hardware_sampler.dart';

const int _gib = 1024 * 1024 * 1024;

HardwareSnapshot _snapshot({
  String cpuName = 'Test CPU',
  String gpuName = 'Test GPU',
  double cpuUsage = 12.4,
  double cpuFrequencyMhz = 2400,
  double? temperatureCelsius,
  bool includeGpu = true,
}) {
  return HardwareSnapshot(
    cpuName: cpuName,
    gpuName: gpuName,
    logicalProcessors: 8,
    cpuUsagePercent: cpuUsage,
    cpuFrequencyMhz: cpuFrequencyMhz,
    temperatureCelsius: temperatureCelsius,
    gpuUsagePercent: includeGpu ? 38 : null,
    gpuMemoryUsedBytes: includeGpu ? 4 * _gib : null,
    gpuMemoryTotalBytes: includeGpu ? 8 * _gib : null,
    gpuMemoryShared: true,
    memoryUsedBytes: 8 * _gib,
    memoryTotalBytes: 16 * _gib,
    diskUsedBytes: 100 * _gib,
    diskTotalBytes: 200 * _gib,
    diskLabel: 'C:',
    uptime: const Duration(hours: 2),
    sampledAt: DateTime.utc(2026, 12, 20, 4, 45, 21),
  );
}

const _usageOnly =
    'CPU 12% | 2.40GHz | GPU 38% | VRAM 50% (4.0/8.0GB) | '
    'RAM 50% (8.0/16.0GB) | C: 50% (100/200GB)';

void main() {
  group('buildHardwareMessage', () {
    test(
      'formats usage, frequency, GPU, VRAM, and device names on one line',
      () {
        expect(
          buildHardwareMessage(_snapshot(), const HardwareDisplayOptions()),
          '$_usageOnly | CPU: Test CPU | GPU: Test GPU',
        );
      },
    );

    test('honors field visibility toggles', () {
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(showNames: false, showDisk: false),
        ),
        'CPU 12% | 2.40GHz | GPU 38% | VRAM 50% (4.0/8.0GB) | '
        'RAM 50% (8.0/16.0GB)',
      );
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showCpu: false,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'CPU: Test CPU | GPU: Test GPU',
      );
    });

    test('keeps CPU frequency independent from CPU usage', () {
      expect(
        buildHardwareMessage(
          _snapshot(cpuFrequencyMhz: 3456),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: true,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'CPU 12%',
      );
      expect(
        buildHardwareMessage(
          _snapshot(cpuFrequencyMhz: 3456),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: true,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        '3.46GHz',
      );
      expect(
        buildHardwareMessage(
          _snapshot(cpuFrequencyMhz: 3456),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: true,
            showCpuFrequency: true,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'CPU 12% | 3.46GHz',
      );
    });

    test('supports GPU usage and VRAM as independent optional fields', () {
      const base = HardwareDisplayOptions(
        showNames: false,
        showCpu: false,
        showCpuFrequency: false,
        showMemory: false,
        showDisk: false,
      );
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'GPU 38%',
      );
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showGpu: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'VRAM 50% (4.0/8.0GB)',
      );
      expect(
        buildHardwareMessage(_snapshot(), base),
        'GPU 38% | VRAM 50% (4.0/8.0GB)',
      );
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showMemory: false,
            showDisk: false,
            multiline: true,
          ),
        ),
        'GPU 38% | VRAM 50% (4.0/8.0GB)',
      );
    });

    test('omits unavailable GPU metrics', () {
      expect(
        buildHardwareMessage(
          _snapshot(includeGpu: false),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        isEmpty,
      );
    });

    test('returns an empty string when every content option is disabled', () {
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        isEmpty,
      );
    });

    test('keeps usage fields and truncates long device names to 144 chars', () {
      final message = buildHardwareMessage(
        _snapshot(
          cpuName: 'Extremely Long Processor Name ' * 4,
          gpuName: 'Extremely Long Graphics Adapter Name ' * 4,
        ),
        const HardwareDisplayOptions(),
      );

      expect(message.length, lessThanOrEqualTo(144));
      expect(message, startsWith(_usageOnly));
      expect(message, endsWith('...'));
    });

    test('drops names before dropping usage when space is short', () {
      final message = buildHardwareMessage(
        _snapshot(cpuName: 'X' * 180, gpuName: 'Y' * 180),
        const HardwareDisplayOptions(
          showCpuFrequency: false,
          showGpu: false,
          showVram: false,
        ),
        maxLength: 62,
      );

      expect(message.length, lessThanOrEqualTo(62));
      expect(message, 'CPU 12% | RAM 50% (8.0/16.0GB) | C: 50% (100/200GB)');
    });

    test('normalizes device names to printable ASCII', () {
      expect(
        buildHardwareMessage(
          _snapshot(
            cpuName: 'Intel\u00ae   Core\u2122\nCPU',
            gpuName: 'GPU\u00a0X',
          ),
          const HardwareDisplayOptions(
            showCpu: false,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        'CPU: Intel Core CPU | GPU: GPUX',
      );
    });

    test('supports multiline output plus threads and uptime', () {
      final message = buildHardwareMessage(
        _snapshot(),
        const HardwareDisplayOptions(
          multiline: true,
          showThreads: true,
          showUptime: true,
        ),
      );

      expect(
        message,
        'CPU 12%\n'
        'CPU 2.40GHz\n'
        'GPU 38% | VRAM 50% (4.0/8.0GB)\n'
        'RAM 50% (8.0/16.0GB)\n'
        'C: 50% (100/200GB)\n'
        'Threads 8\n'
        'Uptime 2h 0m\n'
        'CPU: Test CPU\n'
        'GPU: Test GPU',
      );
      expect(message.split('\n').length, 9);
      expect(message.length, lessThanOrEqualTo(144));
    });

    test('default multiline message stays under the nine-line limit', () {
      final message = buildHardwareMessage(
        _snapshot(),
        const HardwareDisplayOptions(multiline: true),
      );
      expect(message.split('\n').length, 7);
      expect(message, contains('GPU 38% | VRAM 50% (4.0/8.0GB)'));
    });

    test('applies custom prefix and suffix to a single-line message', () {
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: true,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
            prefix: '[PC]',
            suffix: '#VR',
          ),
        ),
        '[PC] CPU 12% #VR',
      );
    });

    test('capacity detail can be hidden independently from usage', () {
      expect(
        buildHardwareMessage(
          _snapshot(),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showGpu: false,
            showVram: false,
            showMemoryDetail: false,
            showDiskDetail: false,
          ),
        ),
        'RAM 50% | C: 50%',
      );
    });

    test('includes temperature only when a sensor reading is available', () {
      const options = HardwareDisplayOptions(
        showNames: false,
        showCpuFrequency: false,
        showGpu: false,
        showVram: false,
        showMemory: false,
        showDisk: false,
      );
      expect(
        buildHardwareMessage(_snapshot(temperatureCelsius: 58.6), options),
        'CPU 12% | Temp 59C',
      );
      expect(
        buildHardwareMessage(
          _snapshot(temperatureCelsius: 58.6),
          const HardwareDisplayOptions(
            showNames: false,
            showCpu: false,
            showCpuFrequency: false,
            showTemperature: false,
            showGpu: false,
            showVram: false,
            showMemory: false,
            showDisk: false,
          ),
        ),
        isEmpty,
      );
      expect(buildHardwareMessage(_snapshot(), options), 'CPU 12%');
    });

    test('merges temperature into a CPU line in multiline mode', () {
      final message = buildHardwareMessage(
        _snapshot(temperatureCelsius: 58.6),
        const HardwareDisplayOptions(
          multiline: true,
          showThreads: true,
          showUptime: true,
        ),
      );
      expect(message, startsWith('CPU 12% | Temp 59C\nCPU 2.40GHz\n'));
      expect(message.split('\n').length, 9);
      expect(message.length, lessThanOrEqualTo(144));
    });

    test('keeps temperature on its own line when CPU fields are hidden', () {
      final message = buildHardwareMessage(
        _snapshot(temperatureCelsius: 58.6),
        const HardwareDisplayOptions(
          showNames: false,
          showCpu: false,
          showCpuFrequency: false,
          showGpu: false,
          showVram: false,
          showMemory: false,
          showDisk: false,
          multiline: true,
        ),
      );
      expect(message, 'Temp 59C');
    });
  });

  test('WindowsHardwareSource reads plausible live readings', () {
    if (!Platform.isWindows) {
      return;
    }
    final sampler = WindowsHardwareSource();
    try {
      sampler.sample();
      final snapshot = sampler.sample();

      expect(snapshot.cpuName, isNotEmpty);
      expect(snapshot.logicalProcessors, greaterThan(0));
      expect(snapshot.cpuUsagePercent, inInclusiveRange(0, 100));
      expect(snapshot.cpuFrequencyMhz, greaterThan(0));
      expect(snapshot.gpuName, isNotEmpty);
      if (snapshot.temperatureCelsius != null) {
        expect(snapshot.temperatureCelsius!, inInclusiveRange(-30, 150));
      }
      expect(snapshot.gpuUsagePercent, isNotNull);
      expect(snapshot.gpuUsagePercent!, inInclusiveRange(0, 100));
      expect(snapshot.gpuMemoryUsedBytes, isNotNull);
      expect(snapshot.gpuMemoryUsedBytes!, greaterThanOrEqualTo(0));
      expect(snapshot.gpuMemoryTotalBytes, greaterThan(0));
      expect(snapshot.gpuMemoryUsagePercent, inInclusiveRange(0, 100));
      expect(snapshot.memoryTotalBytes, greaterThan(0));
      expect(
        snapshot.memoryUsedBytes,
        inInclusiveRange(0, snapshot.memoryTotalBytes),
      );
      expect(snapshot.diskTotalBytes, greaterThan(0));
      expect(
        snapshot.diskUsedBytes,
        inInclusiveRange(0, snapshot.diskTotalBytes),
      );
      expect(snapshot.diskLabel, 'C:');
    } finally {
      sampler.dispose();
    }
  });
}
