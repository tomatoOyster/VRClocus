import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

class HardwareSnapshot {
  const HardwareSnapshot({
    required this.cpuName,
    required this.gpuName,
    required this.logicalProcessors,
    required this.cpuUsagePercent,
    required this.cpuFrequencyMhz,
    this.temperatureCelsius,
    this.gpuUsagePercent,
    this.gpuMemoryUsedBytes,
    this.gpuMemoryTotalBytes,
    this.gpuMemoryShared = false,
    required this.memoryUsedBytes,
    required this.memoryTotalBytes,
    required this.diskUsedBytes,
    required this.diskTotalBytes,
    required this.diskLabel,
    required this.uptime,
    required this.sampledAt,
  });

  final String cpuName;
  final String gpuName;
  final int logicalProcessors;
  final double cpuUsagePercent;
  final double cpuFrequencyMhz;
  final double? temperatureCelsius;
  final double? gpuUsagePercent;
  final int? gpuMemoryUsedBytes;
  final int? gpuMemoryTotalBytes;
  final bool gpuMemoryShared;
  final int memoryUsedBytes;
  final int memoryTotalBytes;
  final int diskUsedBytes;
  final int diskTotalBytes;
  final String diskLabel;
  final Duration uptime;
  final DateTime sampledAt;

  double get memoryUsagePercent {
    if (memoryTotalBytes <= 0) {
      return 0;
    }
    return (memoryUsedBytes / memoryTotalBytes * 100)
        .clamp(0.0, 100.0)
        .toDouble();
  }

  double get diskUsagePercent {
    if (diskTotalBytes <= 0) {
      return 0;
    }
    return (diskUsedBytes / diskTotalBytes * 100).clamp(0.0, 100.0).toDouble();
  }

  double? get gpuMemoryUsagePercent {
    final used = gpuMemoryUsedBytes;
    final total = gpuMemoryTotalBytes;
    if (used == null || total == null || total <= 0) {
      return null;
    }
    return (used / total * 100).clamp(0.0, 100.0).toDouble();
  }
}

class HardwareDisplayOptions {
  const HardwareDisplayOptions({
    this.showNames = true,
    this.showCpu = true,
    this.showCpuFrequency = true,
    this.showTemperature = true,
    this.showGpu = true,
    this.showVram = true,
    this.showMemory = true,
    this.showDisk = true,
    this.showMemoryDetail = true,
    this.showDiskDetail = true,
    this.showThreads = false,
    this.showUptime = false,
    this.multiline = false,
    this.prefix = '',
    this.suffix = '',
  });

  final bool showNames;
  final bool showCpu;
  final bool showCpuFrequency;
  final bool showTemperature;
  final bool showGpu;
  final bool showVram;
  final bool showMemory;
  final bool showDisk;
  final bool showMemoryDetail;
  final bool showDiskDetail;
  final bool showThreads;
  final bool showUptime;
  final bool multiline;
  final String prefix;
  final String suffix;

  bool get hasAnyContent =>
      showNames ||
      showCpu ||
      showCpuFrequency ||
      showTemperature ||
      showGpu ||
      showVram ||
      showMemory ||
      showDisk ||
      showThreads ||
      showUptime;
}

abstract class HardwareSource {
  HardwareSnapshot sample();

  void dispose() {}
}

/// Builds the compact, ASCII-only message sent through VRChat's chatbox.
String buildHardwareMessage(
  HardwareSnapshot snapshot,
  HardwareDisplayOptions options, {
  int maxLength = 144,
}) {
  final usageParts = <String>[];
  String? temperatureToken;
  if (options.showTemperature && snapshot.temperatureCelsius != null) {
    temperatureToken = 'Temp ${snapshot.temperatureCelsius!.round()}C';
  }
  if (options.showCpu) {
    var token = 'CPU ${_percent(snapshot.cpuUsagePercent)}%';
    if (options.multiline && temperatureToken != null) {
      token = '$token | $temperatureToken';
      temperatureToken = null;
    }
    usageParts.add(token);
  }
  if (options.showCpuFrequency) {
    var token = options.multiline
        ? 'CPU ${_formatFrequency(snapshot.cpuFrequencyMhz)}'
        : _formatFrequency(snapshot.cpuFrequencyMhz);
    if (options.multiline && temperatureToken != null) {
      token = '$token | $temperatureToken';
      temperatureToken = null;
    }
    usageParts.add(token);
  }
  if (temperatureToken != null) {
    usageParts.add(temperatureToken);
  }
  String? gpuToken;
  if (options.showGpu && snapshot.gpuUsagePercent != null) {
    gpuToken = 'GPU ${_percent(snapshot.gpuUsagePercent!)}%';
  }
  String? vramToken;
  if (options.showVram) {
    final used = snapshot.gpuMemoryUsedBytes;
    final total = snapshot.gpuMemoryTotalBytes;
    final percent = snapshot.gpuMemoryUsagePercent;
    if (used != null && total != null && total > 0 && percent != null) {
      vramToken =
          'VRAM ${_percent(percent)}% '
          '(${_gigabytes(used, decimals: true)}/'
          '${_gigabytes(total, decimals: true)}GB)';
    }
  }
  if (gpuToken != null && vramToken != null && options.multiline) {
    // Keep GPU usage and VRAM on one line so selecting every option still
    // fits VRChat's nine-line chatbox limit.
    usageParts.add('$gpuToken | $vramToken');
  } else {
    if (gpuToken != null) {
      usageParts.add(gpuToken);
    }
    if (vramToken != null) {
      usageParts.add(vramToken);
    }
  }
  if (options.showMemory) {
    final detail = options.showMemoryDetail
        ? ' (${_gigabytes(snapshot.memoryUsedBytes, decimals: true)}/'
              '${_gigabytes(snapshot.memoryTotalBytes, decimals: true)}GB)'
        : '';
    usageParts.add('RAM ${_percent(snapshot.memoryUsagePercent)}%$detail');
  }
  if (options.showDisk) {
    final detail = options.showDiskDetail
        ? ' (${_gigabytes(snapshot.diskUsedBytes)}/'
              '${_gigabytes(snapshot.diskTotalBytes)}GB)'
        : '';
    usageParts.add(
      '${_ascii(snapshot.diskLabel)} '
      '${_percent(snapshot.diskUsagePercent)}%$detail',
    );
  }
  if (options.showThreads) {
    usageParts.add('Threads ${snapshot.logicalProcessors}');
  }
  if (options.showUptime) {
    usageParts.add('Uptime ${_formatUptime(snapshot.uptime)}');
  }

  final nameParts = <String>[];
  if (options.showNames) {
    final cpu = _ascii(snapshot.cpuName);
    final gpu = _ascii(snapshot.gpuName);
    if (cpu.isNotEmpty) {
      nameParts.add('CPU: $cpu');
    }
    if (gpu.isNotEmpty) {
      nameParts.add('GPU: $gpu');
    }
  }

  if (usageParts.isEmpty && nameParts.isEmpty) {
    return '';
  }

  final separator = options.multiline ? '\n' : ' | ';
  final prefix = _cleanAffix(options.prefix);
  final suffix = _cleanAffix(options.suffix);
  final prefixPart = prefix.isEmpty ? '' : '$prefix ';
  final suffixPart = suffix.isEmpty ? '' : ' $suffix';
  final usage = usageParts.join(separator);
  final names = nameParts.join(separator);
  final body = <String>[
    if (usage.isNotEmpty) usage,
    if (names.isNotEmpty) names,
  ].join(separator);
  final full = '$prefixPart$body$suffixPart';
  if (full.length <= maxLength) {
    return full;
  }

  final base = usage.isEmpty ? '' : '$prefixPart$usage$suffixPart';
  if (names.isEmpty) {
    return _truncate(full, maxLength);
  }
  if (usage.isEmpty) {
    final available = maxLength - prefixPart.length - suffixPart.length;
    if (available <= 0) {
      return _truncate(full, maxLength);
    }
    return '$prefixPart${_truncate(names, available)}$suffixPart';
  }
  if (base.length > maxLength) {
    return _truncate(base, maxLength);
  }

  final nameSeparator = separator.length;
  final remaining =
      maxLength -
      prefixPart.length -
      usage.length -
      nameSeparator -
      suffixPart.length;
  if (remaining < 16) {
    return base;
  }
  return '$prefixPart$usage$separator'
      '${_truncate(names, remaining)}$suffixPart';
}

/// Reads live CPU, memory, and system-disk usage through Win32 APIs.
class WindowsHardwareSource implements HardwareSource {
  WindowsHardwareSource() {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final advapi32 = DynamicLibrary.open('advapi32.dll');
    final powrprof = DynamicLibrary.open('powrprof.dll');

    _getSystemTimes = kernel32
        .lookupFunction<_GetSystemTimesNative, _GetSystemTimesDart>(
          'GetSystemTimes',
        );
    _globalMemoryStatusEx = kernel32
        .lookupFunction<_GlobalMemoryStatusExNative, _GlobalMemoryStatusExDart>(
          'GlobalMemoryStatusEx',
        );
    _getDiskFreeSpaceExW = kernel32
        .lookupFunction<_GetDiskFreeSpaceExWNative, _GetDiskFreeSpaceExWDart>(
          'GetDiskFreeSpaceExW',
        );
    _getTickCount64 = kernel32
        .lookupFunction<_GetTickCount64Native, _GetTickCount64Dart>(
          'GetTickCount64',
        );
    _callNtPowerInformation = powrprof
        .lookupFunction<
          _CallNtPowerInformationNative,
          _CallNtPowerInformationDart
        >('CallNtPowerInformation');
    _regGetValueW = advapi32
        .lookupFunction<_RegGetValueWNative, _RegGetValueWDart>('RegGetValueW');
    _regOpenKeyExW = advapi32
        .lookupFunction<_RegOpenKeyExWNative, _RegOpenKeyExWDart>(
          'RegOpenKeyExW',
        );
    _regEnumKeyExW = advapi32
        .lookupFunction<_RegEnumKeyExWNative, _RegEnumKeyExWDart>(
          'RegEnumKeyExW',
        );
    _regCloseKey = advapi32
        .lookupFunction<_RegCloseKeyNative, _RegCloseKeyDart>('RegCloseKey');

    _cpuName =
        (_readRegistryString(
                  _hkeyLocalMachine,
                  r'HARDWARE\DESCRIPTION\System\CentralProcessor\0',
                  'ProcessorNameString',
                ) ??
                'Unknown CPU')
            .trim();
    final gpu = _readGpuInfo();
    _gpuName = gpu.$1;
    _gpuDedicatedMemoryBytes = gpu.$2;
    _gpuSampler = _PdhGpuSampler();
    _thermalSampler = _PdhThermalSampler();
    _cpuBaseMhz =
        _readRegistryDword(
          _hkeyLocalMachine,
          r'HARDWARE\DESCRIPTION\System\CentralProcessor\0',
          '~MHz',
        ) ??
        0;

    final systemDrive = Platform.environment['SystemDrive'] ?? 'C:';
    _diskRoot = systemDrive.endsWith(r'\') ? systemDrive : '$systemDrive\\';
    _diskLabel = _diskRoot.length >= 2
        ? _diskRoot.substring(0, 2).toUpperCase()
        : 'C:';
  }

  static const int _hkeyLocalMachine = 0x80000002;
  static const int _keyRead = 0x20019;
  static const int _rrfRtRegSz = 0x2;
  static const int _rrfRtRegDword = 0x4;
  static const int _rrfRtRegBinary = 0x8;
  static const int _rrfRtRegQword = 0x40;

  late final _GetSystemTimesDart _getSystemTimes;
  late final _GlobalMemoryStatusExDart _globalMemoryStatusEx;
  late final _GetDiskFreeSpaceExWDart _getDiskFreeSpaceExW;
  late final _GetTickCount64Dart _getTickCount64;
  late final _CallNtPowerInformationDart _callNtPowerInformation;
  late final _RegGetValueWDart _regGetValueW;
  late final _RegOpenKeyExWDart _regOpenKeyExW;
  late final _RegEnumKeyExWDart _regEnumKeyExW;
  late final _RegCloseKeyDart _regCloseKey;

  late final String _cpuName;
  late final String _gpuName;
  late final int _gpuDedicatedMemoryBytes;
  late final _PdhGpuSampler _gpuSampler;
  late final _PdhThermalSampler _thermalSampler;
  late final String _diskRoot;
  late final String _diskLabel;
  late final int _cpuBaseMhz;
  int? _previousIdle;
  int? _previousTotal;
  double _lastCpuUsage = 0;

  @override
  HardwareSnapshot sample() {
    final cpuUsage = _sampleCpuUsage();
    final memory = _sampleMemory();
    final disk = _sampleDisk();
    final uptime = Duration(milliseconds: _getTickCount64().toInt());
    final gpu = _gpuSampler.sample(
      dedicatedCapacityBytes: _gpuDedicatedMemoryBytes,
      sharedCapacityBytes: memory.$2 ~/ 2,
    );

    return HardwareSnapshot(
      cpuName: _cpuName,
      gpuName: _gpuName,
      logicalProcessors: Platform.numberOfProcessors,
      cpuUsagePercent: cpuUsage,
      cpuFrequencyMhz: _sampleCpuFrequencyMhz(),
      temperatureCelsius: _thermalSampler.sample(),
      gpuUsagePercent: gpu.usagePercent,
      gpuMemoryUsedBytes: gpu.memoryUsedBytes,
      gpuMemoryTotalBytes: gpu.memoryTotalBytes,
      gpuMemoryShared: gpu.memoryShared,
      memoryUsedBytes: memory.$1,
      memoryTotalBytes: memory.$2,
      diskUsedBytes: disk.$1,
      diskTotalBytes: disk.$2,
      diskLabel: _diskLabel,
      uptime: uptime,
      sampledAt: DateTime.now(),
    );
  }

  @override
  void dispose() {
    _gpuSampler.dispose();
    _thermalSampler.dispose();
  }

  double _sampleCpuUsage() {
    final idle = calloc<_FileTime>();
    final kernel = calloc<_FileTime>();
    final user = calloc<_FileTime>();
    try {
      if (_getSystemTimes(idle, kernel, user) == 0) {
        return _lastCpuUsage;
      }
      final idleTime = _toInt(idle.ref);
      final totalTime = _toInt(kernel.ref) + _toInt(user.ref);
      final previousIdle = _previousIdle;
      final previousTotal = _previousTotal;
      _previousIdle = idleTime;
      _previousTotal = totalTime;

      if (previousIdle == null || previousTotal == null) {
        return 0;
      }
      final totalDelta = totalTime - previousTotal;
      final idleDelta = idleTime - previousIdle;
      if (totalDelta <= 0) {
        return _lastCpuUsage;
      }
      final usage = ((totalDelta - idleDelta) / totalDelta * 100)
          .clamp(0.0, 100.0)
          .toDouble();
      _lastCpuUsage = usage;
      return usage;
    } finally {
      calloc.free(idle);
      calloc.free(kernel);
      calloc.free(user);
    }
  }

  double _sampleCpuFrequencyMhz() {
    final count = Platform.numberOfProcessors;
    if (count > 0) {
      final info = calloc<_ProcessorPowerInformation>(count);
      try {
        final bytes = count * sizeOf<_ProcessorPowerInformation>();
        final status = _callNtPowerInformation(
          11, // ProcessorInformation
          nullptr,
          0,
          info.cast<Void>(),
          bytes,
        );
        if (status == 0) {
          var total = 0;
          var active = 0;
          for (var i = 0; i < count; i++) {
            final mhz = info[i].currentMhz;
            if (mhz > 0) {
              total += mhz;
              active++;
            }
          }
          if (active > 0) {
            return total / active;
          }
        }
      } finally {
        calloc.free(info);
      }
    }
    return _cpuBaseMhz.toDouble();
  }

  (int, int) _sampleMemory() {
    final status = calloc<_MemoryStatusEx>();
    try {
      status.ref.dwLength = sizeOf<_MemoryStatusEx>();
      if (_globalMemoryStatusEx(status) == 0) {
        throw StateError('无法读取内存使用情况。');
      }
      final total = status.ref.ullTotalPhys;
      final available = status.ref.ullAvailPhys;
      return (total - available, total);
    } finally {
      calloc.free(status);
    }
  }

  (int, int) _sampleDisk() {
    final total = calloc<Uint64>();
    final totalFree = calloc<Uint64>();
    final root = _diskRoot.toNativeUtf16();
    try {
      if (_getDiskFreeSpaceExW(root, nullptr, total, totalFree) == 0) {
        throw StateError('无法读取系统盘使用情况。');
      }
      return (total.value - totalFree.value, total.value);
    } finally {
      calloc.free(root);
      calloc.free(total);
      calloc.free(totalFree);
    }
  }

  (String, int) _readGpuInfo() {
    const classKey =
        r'SYSTEM\CurrentControlSet\Control\Class\'
        r'{4d36e968-e325-11ce-bfc1-08002be10318}';
    final classKeyPtr = classKey.toNativeUtf16();
    final classHandle = calloc<IntPtr>();
    try {
      final openStatus = _regOpenKeyExW(
        _hkeyLocalMachine,
        classKeyPtr,
        0,
        _keyRead,
        classHandle,
      );
      if (openStatus != 0 || classHandle.value == 0) {
        return ('', 0);
      }

      final names = <String>{};
      final memories = <String, int>{};
      final nameBuffer = calloc<Uint16>(256);
      final nameLength = calloc<Uint32>();
      final childHandle = calloc<IntPtr>();
      try {
        for (var index = 0; index < 128; index++) {
          nameLength.value = 256;
          final enumStatus = _regEnumKeyExW(
            classHandle.value,
            index,
            nameBuffer.cast<Utf16>(),
            nameLength,
            nullptr,
            nullptr,
            nullptr,
            nullptr,
          );
          if (enumStatus != 0) {
            break;
          }
          final keyName = String.fromCharCodes(
            nameBuffer.asTypedList(nameLength.value),
          );
          if (keyName.length != 4 || int.tryParse(keyName) == null) {
            continue;
          }

          final childPtr = keyName.toNativeUtf16();
          try {
            final childStatus = _regOpenKeyExW(
              classHandle.value,
              childPtr,
              0,
              _keyRead,
              childHandle,
            );
            if (childStatus != 0 || childHandle.value == 0) {
              continue;
            }
            final description = _readRegistryString(
              childHandle.value,
              null,
              'DriverDesc',
            );
            final trimmed = description?.trim();
            if (trimmed != null && trimmed.isNotEmpty) {
              names.add(trimmed);
              final memory =
                  _readRegistryQword(
                    childHandle.value,
                    null,
                    'HardwareInformation.qwMemorySize',
                  ) ??
                  _readRegistryBinaryDword(
                    childHandle.value,
                    null,
                    'HardwareInformation.MemorySize',
                  );
              if (memory != null && memory > 0) {
                memories[trimmed] = memory;
              }
            }
            _regCloseKey(childHandle.value);
            childHandle.value = 0;
          } finally {
            calloc.free(childPtr);
          }
        }
      } finally {
        _regCloseKey(classHandle.value);
        calloc.free(nameBuffer);
        calloc.free(nameLength);
        calloc.free(childHandle);
      }

      final preferred = names.where((name) {
        final lower = name.toLowerCase();
        return !lower.contains('virtual') &&
            !lower.contains('idd') &&
            !lower.contains('remote') &&
            !lower.contains('basic display') &&
            !lower.contains('parsec');
      }).toList();
      if (preferred.isNotEmpty) {
        final name = preferred.first;
        return (name, memories[name] ?? 0);
      }
      if (names.isNotEmpty) {
        final name = names.first;
        return (name, memories[name] ?? 0);
      }
      return ('', 0);
    } finally {
      calloc.free(classKeyPtr);
      calloc.free(classHandle);
    }
  }

  String? _readRegistryString(int hkey, String? subKey, String valueName) {
    final subKeyPtr = subKey == null ? nullptr : subKey.toNativeUtf16();
    final valuePtr = valueName.toNativeUtf16();
    final size = calloc<Uint32>();
    try {
      size.value = 0;
      var status = _regGetValueW(
        hkey,
        subKeyPtr,
        valuePtr,
        _rrfRtRegSz,
        nullptr,
        nullptr,
        size,
      );
      if ((status != 0 && status != 234) || size.value == 0) {
        return null;
      }

      final byteCount = size.value;
      final buffer = calloc<Uint8>(byteCount + 2);
      try {
        status = _regGetValueW(
          hkey,
          subKeyPtr,
          valuePtr,
          _rrfRtRegSz,
          nullptr,
          buffer.cast<Void>(),
          size,
        );
        if (status != 0) {
          return null;
        }
        final units = buffer.asTypedList(byteCount + 2);
        final codes = <int>[];
        for (var i = 0; i + 1 < units.length; i += 2) {
          final code = units[i] | (units[i + 1] << 8);
          if (code == 0) {
            break;
          }
          codes.add(code);
        }
        return String.fromCharCodes(codes);
      } finally {
        calloc.free(buffer);
      }
    } finally {
      if (subKey != null) {
        calloc.free(subKeyPtr);
      }
      calloc.free(valuePtr);
      calloc.free(size);
    }
  }

  int? _readRegistryDword(int hkey, String? subKey, String valueName) {
    final subKeyPtr = subKey == null ? nullptr : subKey.toNativeUtf16();
    final valuePtr = valueName.toNativeUtf16();
    final data = calloc<Uint32>();
    final size = calloc<Uint32>();
    try {
      size.value = 4;
      final status = _regGetValueW(
        hkey,
        subKeyPtr,
        valuePtr,
        _rrfRtRegDword,
        nullptr,
        data.cast<Void>(),
        size,
      );
      if (status != 0) {
        return null;
      }
      return data.value;
    } finally {
      if (subKey != null) {
        calloc.free(subKeyPtr);
      }
      calloc.free(valuePtr);
      calloc.free(data);
      calloc.free(size);
    }
  }

  int? _readRegistryQword(int hkey, String? subKey, String valueName) {
    final subKeyPtr = subKey == null ? nullptr : subKey.toNativeUtf16();
    final valuePtr = valueName.toNativeUtf16();
    final data = calloc<Uint64>();
    final size = calloc<Uint32>();
    try {
      size.value = 8;
      final status = _regGetValueW(
        hkey,
        subKeyPtr,
        valuePtr,
        _rrfRtRegQword,
        nullptr,
        data.cast<Void>(),
        size,
      );
      if (status != 0 || size.value != 8) {
        return null;
      }
      return data.value;
    } finally {
      if (subKey != null) {
        calloc.free(subKeyPtr);
      }
      calloc.free(valuePtr);
      calloc.free(data);
      calloc.free(size);
    }
  }

  int? _readRegistryBinaryDword(int hkey, String? subKey, String valueName) {
    final subKeyPtr = subKey == null ? nullptr : subKey.toNativeUtf16();
    final valuePtr = valueName.toNativeUtf16();
    final data = calloc<Uint32>();
    final size = calloc<Uint32>();
    try {
      size.value = 4;
      final status = _regGetValueW(
        hkey,
        subKeyPtr,
        valuePtr,
        _rrfRtRegBinary,
        nullptr,
        data.cast<Void>(),
        size,
      );
      if (status != 0 || size.value < 4) {
        return null;
      }
      return data.value;
    } finally {
      if (subKey != null) {
        calloc.free(subKeyPtr);
      }
      calloc.free(valuePtr);
      calloc.free(data);
      calloc.free(size);
    }
  }
}

class _GpuMetrics {
  const _GpuMetrics({
    this.usagePercent,
    this.memoryUsedBytes,
    this.memoryTotalBytes,
    this.memoryShared = false,
  });

  final double? usagePercent;
  final int? memoryUsedBytes;
  final int? memoryTotalBytes;
  final bool memoryShared;
}

class _GpuMemoryCounters {
  int dedicated = 0;
  int shared = 0;
}

/// Reads GPU engine utilization and per-adapter memory usage from PDH.
class _PdhGpuSampler {
  bool _available = false;
  int _query = 0;
  int _engineCounter = 0;
  int _sharedCounter = 0;
  int _dedicatedCounter = 0;
  _GpuMetrics _last = const _GpuMetrics();

  _PdhOpenQueryWDart? _openQuery;
  _PdhCloseQueryDart? _closeQuery;
  _PdhAddEnglishCounterWDart? _addEnglishCounter;
  _PdhCollectQueryDataDart? _collectQueryData;
  _PdhGetFormattedCounterArrayWDart? _getFormattedCounterArray;

  _PdhGpuSampler() {
    try {
      final pdh = DynamicLibrary.open('pdh.dll');
      _openQuery = pdh.lookupFunction<_PdhOpenQueryWNative, _PdhOpenQueryWDart>(
        'PdhOpenQueryW',
      );
      _closeQuery = pdh
          .lookupFunction<_PdhCloseQueryNative, _PdhCloseQueryDart>(
            'PdhCloseQuery',
          );
      _addEnglishCounter = pdh
          .lookupFunction<
            _PdhAddEnglishCounterWNative,
            _PdhAddEnglishCounterWDart
          >('PdhAddEnglishCounterW');
      _collectQueryData = pdh
          .lookupFunction<_PdhCollectQueryDataNative, _PdhCollectQueryDataDart>(
            'PdhCollectQueryData',
          );
      _getFormattedCounterArray = pdh
          .lookupFunction<
            _PdhGetFormattedCounterArrayWNative,
            _PdhGetFormattedCounterArrayWDart
          >('PdhGetFormattedCounterArrayW');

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

      final engine = _addCounter(r'\GPU Engine(*)\Utilization Percentage');
      final shared = _addCounter(r'\GPU Adapter Memory(*)\Shared Usage');
      final dedicated = _addCounter(r'\GPU Adapter Memory(*)\Dedicated Usage');
      if (engine == 0 || shared == 0 || dedicated == 0) {
        dispose();
        return;
      }
      _engineCounter = engine;
      _sharedCounter = shared;
      _dedicatedCounter = dedicated;
      _available = true;
      _collectQueryData?.call(_query);
    } on Object {
      _available = false;
    }
  }

  int _addCounter(String path) {
    final add = _addEnglishCounter;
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

  _GpuMetrics sample({
    required int dedicatedCapacityBytes,
    required int sharedCapacityBytes,
  }) {
    if (!_available || _query == 0) {
      return const _GpuMetrics();
    }
    final collect = _collectQueryData;
    if (collect == null || collect(_query) != 0) {
      return _last;
    }
    final engines = _readArray(_engineCounter);
    final shared = _readArray(_sharedCounter);
    final dedicated = _readArray(_dedicatedCounter);
    if (engines == null && shared == null && dedicated == null) {
      return _last;
    }

    final engineByLuid = <String, double>{};
    if (engines != null) {
      for (final item in engines) {
        final luid = _luidFromName(item.$1);
        if (luid == null) {
          continue;
        }
        final value = item.$2.clamp(0.0, 100.0).toDouble();
        final previous = engineByLuid[luid];
        if (previous == null || value > previous) {
          engineByLuid[luid] = value;
        }
      }
    }

    final memoryByLuid = <String, _GpuMemoryCounters>{};
    if (shared != null) {
      for (final item in shared) {
        final luid = _luidFromName(item.$1);
        if (luid == null) {
          continue;
        }
        final memory = memoryByLuid.putIfAbsent(luid, _GpuMemoryCounters.new);
        memory.shared = item.$2.round().clamp(0, 1 << 62);
      }
    }
    if (dedicated != null) {
      for (final item in dedicated) {
        final luid = _luidFromName(item.$1);
        if (luid == null) {
          continue;
        }
        final memory = memoryByLuid.putIfAbsent(luid, _GpuMemoryCounters.new);
        memory.dedicated = item.$2.round().clamp(0, 1 << 62);
      }
    }

    String? selected;
    var highestUsage = -1.0;
    for (final entry in engineByLuid.entries) {
      if (entry.value > highestUsage) {
        highestUsage = entry.value;
        selected = entry.key;
      }
    }
    if (highestUsage <= 0) {
      var highestMemory = -1;
      for (final entry in memoryByLuid.entries) {
        final total = entry.value.shared + entry.value.dedicated;
        if (total > highestMemory) {
          highestMemory = total;
          selected = entry.key;
        }
      }
    }
    if (selected == null) {
      return const _GpuMetrics();
    }

    final usage = engines == null ? null : (engineByLuid[selected] ?? 0.0);
    int? memoryUsed;
    int? memoryTotal;
    var memoryShared = false;
    if (shared != null || dedicated != null) {
      final memory = memoryByLuid[selected] ?? _GpuMemoryCounters();
      final dedicatedUsed = memory.dedicated;
      final sharedUsed = memory.shared;
      if (sharedUsed > dedicatedUsed && sharedCapacityBytes > 0) {
        memoryUsed = sharedUsed;
        memoryTotal = sharedCapacityBytes;
        memoryShared = true;
      } else if (dedicatedUsed > 0 && dedicatedCapacityBytes > 0) {
        memoryUsed = dedicatedUsed;
        memoryTotal = dedicatedCapacityBytes;
      } else if (sharedCapacityBytes > 0) {
        memoryUsed = sharedUsed;
        memoryTotal = sharedCapacityBytes;
        memoryShared = true;
      } else if (dedicatedCapacityBytes > 0) {
        memoryUsed = dedicatedUsed;
        memoryTotal = dedicatedCapacityBytes;
      }
    }
    _last = _GpuMetrics(
      usagePercent: usage,
      memoryUsedBytes: memoryUsed,
      memoryTotalBytes: memoryTotal,
      memoryShared: memoryShared,
    );
    return _last;
  }

  List<(String, double)>? _readArray(int counter) {
    final formatted = _getFormattedCounterArray;
    if (counter == 0 || formatted == null) {
      return null;
    }
    final bufferSize = calloc<Uint32>();
    final itemCount = calloc<Uint32>();
    try {
      var status = formatted(
        counter,
        _pdhFmtDouble,
        bufferSize,
        itemCount,
        nullptr,
      );
      if (status != 0 && status != _pdhMoreData) {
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
            _pdhFmtDouble,
            size,
            count,
            buffer.cast<_PdhFmtCounterValueItem>(),
          );
          if (status != 0) {
            return null;
          }
          final items = buffer.cast<_PdhFmtCounterValueItem>();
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

/// Reads the Windows ACPI thermal-zone temperature through PDH.
///
/// `High Precision Temperature` is reported in tenths of a Kelvin; the
/// fallback `Temperature` counter is reported in Kelvin. Both are converted
/// to degrees Celsius. A machine may expose no thermal zone at all, in which
/// case [sample] returns null and the temperature item is omitted.
class _PdhThermalSampler {
  bool _available = false;
  int _query = 0;
  int _highPrecisionCounter = 0;
  int _regularCounter = 0;
  double? _last;

  _PdhOpenQueryWDart? _openQuery;
  _PdhCloseQueryDart? _closeQuery;
  _PdhAddEnglishCounterWDart? _addEnglishCounter;
  _PdhCollectQueryDataDart? _collectQueryData;
  _PdhGetFormattedCounterArrayWDart? _getFormattedCounterArray;

  _PdhThermalSampler() {
    try {
      final pdh = DynamicLibrary.open('pdh.dll');
      _openQuery = pdh.lookupFunction<_PdhOpenQueryWNative, _PdhOpenQueryWDart>(
        'PdhOpenQueryW',
      );
      _closeQuery = pdh
          .lookupFunction<_PdhCloseQueryNative, _PdhCloseQueryDart>(
            'PdhCloseQuery',
          );
      _addEnglishCounter = pdh
          .lookupFunction<
            _PdhAddEnglishCounterWNative,
            _PdhAddEnglishCounterWDart
          >('PdhAddEnglishCounterW');
      _collectQueryData = pdh
          .lookupFunction<_PdhCollectQueryDataNative, _PdhCollectQueryDataDart>(
            'PdhCollectQueryData',
          );
      _getFormattedCounterArray = pdh
          .lookupFunction<
            _PdhGetFormattedCounterArrayWNative,
            _PdhGetFormattedCounterArrayWDart
          >('PdhGetFormattedCounterArrayW');

      final query = calloc<IntPtr>();
      try {
        if (_openQuery!(nullptr, 0, query) != 0 || query.value == 0) {
          return;
        }
        _query = query.value;
      } finally {
        calloc.free(query);
      }

      _highPrecisionCounter = _addCounter(
        r'\Thermal Zone Information(*)\High Precision Temperature',
      );
      _regularCounter = _addCounter(
        r'\Thermal Zone Information(*)\Temperature',
      );
      if (_highPrecisionCounter == 0 && _regularCounter == 0) {
        dispose();
        return;
      }
      _available = true;
      _collectQueryData?.call(_query);
    } on Object {
      _available = false;
    }
  }

  int _addCounter(String path) {
    final add = _addEnglishCounter;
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

  double? sample() {
    if (!_available || _query == 0) {
      return _last;
    }
    final collect = _collectQueryData;
    if (collect == null || collect(_query) != 0) {
      return _last;
    }
    final highPrecision = _readTemperature(_highPrecisionCounter, true);
    if (highPrecision != null) {
      _last = highPrecision;
      return _last;
    }
    final regular = _readTemperature(_regularCounter, false);
    if (regular != null) {
      _last = regular;
      return _last;
    }
    return _last;
  }

  double? _readTemperature(int counter, bool highPrecision) {
    final values = _readArray(counter);
    if (values == null) {
      return null;
    }
    double? highest;
    for (final entry in values) {
      final raw = entry.$2;
      if (!raw.isFinite || raw <= 0) {
        continue;
      }
      final celsius = highPrecision ? raw / 10.0 - 273.15 : raw - 273.15;
      if (celsius < -30 || celsius > 150) {
        continue;
      }
      if (highest == null || celsius > highest) {
        highest = celsius;
      }
    }
    return highest;
  }

  List<(String, double)>? _readArray(int counter) {
    final formatted = _getFormattedCounterArray;
    if (counter == 0 || formatted == null) {
      return null;
    }
    final bufferSize = calloc<Uint32>();
    final itemCount = calloc<Uint32>();
    try {
      var status = formatted(
        counter,
        _pdhFmtDouble,
        bufferSize,
        itemCount,
        nullptr,
      );
      if (status != 0 && status != _pdhMoreData) {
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
            _pdhFmtDouble,
            size,
            count,
            buffer.cast<_PdhFmtCounterValueItem>(),
          );
          if (status != 0) {
            return null;
          }
          final items = buffer.cast<_PdhFmtCounterValueItem>();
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

final RegExp _gpuLuidPattern = RegExp(r'luid_(0x[0-9a-fA-F]+_0x[0-9a-fA-F]+)');

const int _pdhFmtDouble = 0x00000200;
const int _pdhMoreData = -2147481646;

String? _luidFromName(String name) {
  return _gpuLuidPattern.firstMatch(name)?.group(1);
}

final class _FileTime extends Struct {
  @Uint32()
  external int low;

  @Uint32()
  external int high;
}

final class _MemoryStatusEx extends Struct {
  @Uint32()
  external int dwLength;

  @Uint32()
  external int dwMemoryLoad;

  @Uint64()
  external int ullTotalPhys;

  @Uint64()
  external int ullAvailPhys;

  @Uint64()
  external int ullTotalPageFile;

  @Uint64()
  external int ullAvailPageFile;

  @Uint64()
  external int ullTotalVirtual;

  @Uint64()
  external int ullAvailVirtual;

  @Uint64()
  external int ullAvailExtendedVirtual;
}

final class _ProcessorPowerInformation extends Struct {
  @Uint32()
  external int number;

  @Uint32()
  external int maxMhz;

  @Uint32()
  external int currentMhz;

  @Uint32()
  external int mhzLimit;

  @Uint32()
  external int maxIdleState;

  @Uint32()
  external int currentIdleState;
}

final class _PdhFmtCounterValue extends Struct {
  @Uint32()
  external int cStatus;

  @Uint32()
  external int reserved;

  @Double()
  external double doubleValue;
}

final class _PdhFmtCounterValueItem extends Struct {
  external Pointer<Utf16> name;

  external _PdhFmtCounterValue value;
}

typedef _GetSystemTimesNative = Int32 Function(
  Pointer<_FileTime>,
  Pointer<_FileTime>,
  Pointer<_FileTime>,
);
typedef _GetSystemTimesDart = int Function(
  Pointer<_FileTime>,
  Pointer<_FileTime>,
  Pointer<_FileTime>,
);
typedef _GlobalMemoryStatusExNative = Int32 Function(Pointer<_MemoryStatusEx>);
typedef _GlobalMemoryStatusExDart = int Function(Pointer<_MemoryStatusEx>);
typedef _GetDiskFreeSpaceExWNative = Int32 Function(
  Pointer<Utf16>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
);
typedef _GetDiskFreeSpaceExWDart = int Function(
  Pointer<Utf16>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
);
typedef _GetTickCount64Native = Uint64 Function();
typedef _GetTickCount64Dart = int Function();
typedef _CallNtPowerInformationNative = Int32 Function(
  Uint32,
  Pointer<Void>,
  Uint32,
  Pointer<Void>,
  Uint32,
);
typedef _CallNtPowerInformationDart = int Function(
  int,
  Pointer<Void>,
  int,
  Pointer<Void>,
  int,
);
typedef _PdhOpenQueryWNative = Int32 Function(
  Pointer<Utf16>,
  IntPtr,
  Pointer<IntPtr>,
);
typedef _PdhOpenQueryWDart = int Function(Pointer<Utf16>, int, Pointer<IntPtr>);
typedef _PdhCloseQueryNative = Int32 Function(IntPtr);
typedef _PdhCloseQueryDart = int Function(int);
typedef _PdhAddEnglishCounterWNative = Int32 Function(
  IntPtr,
  Pointer<Utf16>,
  IntPtr,
  Pointer<IntPtr>,
);
typedef _PdhAddEnglishCounterWDart = int Function(
  int,
  Pointer<Utf16>,
  int,
  Pointer<IntPtr>,
);
typedef _PdhCollectQueryDataNative = Int32 Function(IntPtr);
typedef _PdhCollectQueryDataDart = int Function(int);
typedef _PdhGetFormattedCounterArrayWNative = Int32 Function(
  IntPtr,
  Uint32,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_PdhFmtCounterValueItem>,
);
typedef _PdhGetFormattedCounterArrayWDart = int Function(
  int,
  int,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_PdhFmtCounterValueItem>,
);
typedef _RegGetValueWNative = Int32 Function(
  IntPtr,
  Pointer<Utf16>,
  Pointer<Utf16>,
  Uint32,
  Pointer<Uint32>,
  Pointer<Void>,
  Pointer<Uint32>,
);
typedef _RegGetValueWDart = int Function(
  int,
  Pointer<Utf16>,
  Pointer<Utf16>,
  int,
  Pointer<Uint32>,
  Pointer<Void>,
  Pointer<Uint32>,
);
typedef _RegOpenKeyExWNative = Int32 Function(
  IntPtr,
  Pointer<Utf16>,
  Uint32,
  Uint32,
  Pointer<IntPtr>,
);
typedef _RegOpenKeyExWDart = int Function(
  int,
  Pointer<Utf16>,
  int,
  int,
  Pointer<IntPtr>,
);
typedef _RegEnumKeyExWNative = Int32 Function(
  IntPtr,
  Uint32,
  Pointer<Utf16>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_FileTime>,
);
typedef _RegEnumKeyExWDart = int Function(
  int,
  int,
  Pointer<Utf16>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<Uint32>,
  Pointer<_FileTime>,
);
typedef _RegCloseKeyNative = Int32 Function(IntPtr hKey);
typedef _RegCloseKeyDart = int Function(int hKey);

int _toInt(_FileTime value) => (value.high << 32) | value.low;

int _percent(double value) => value.clamp(0.0, 100.0).round();

String _formatFrequency(double megahertz) {
  if (megahertz <= 0) {
    return 'N/A';
  }
  return '${(megahertz / 1000).toStringAsFixed(2)}GHz';
}

String _formatUptime(Duration duration) {
  if (duration.inDays > 0) {
    return '${duration.inDays}d ${duration.inHours % 24}h '
        '${duration.inMinutes % 60}m';
  }
  if (duration.inHours > 0) {
    return '${duration.inHours}h ${duration.inMinutes % 60}m';
  }
  return '${duration.inMinutes}m';
}

String _cleanAffix(String value) {
  return value.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
}

String _gigabytes(int bytes, {bool decimals = false}) {
  const bytesPerGigabyte = 1024 * 1024 * 1024;
  final gigabytes = bytes / bytesPerGigabyte;
  return decimals ? gigabytes.toStringAsFixed(1) : gigabytes.round().toString();
}

String _ascii(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 32 && rune <= 126) {
      buffer.writeCharCode(rune);
    } else if (rune == 9 || rune == 10 || rune == 13) {
      buffer.write(' ');
    }
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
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
