import 'dart:convert';
import 'dart:io';

enum LocationFormat { hemisphere, decimal }

LocationFormat locationFormatFromId(String? id) {
  return LocationFormat.values.firstWhere(
    (value) => value.name == id,
    orElse: () => LocationFormat.hemisphere,
  );
}

class LocationException implements Exception {
  const LocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocationSnapshot {
  const LocationSnapshot({
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    this.accuracyMeters,
    this.altitudeMeters,
    this.positionSource = 'Unknown',
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? altitudeMeters;
  final String positionSource;
  final DateTime capturedAt;

  bool get isManual => positionSource == 'manual';
}

class LocationDisplayOptions {
  const LocationDisplayOptions({
    this.decimalPlaces = 4,
    this.format = LocationFormat.hemisphere,
    this.showAccuracy = true,
    this.multiline = false,
    this.prefix = '',
    this.suffix = '',
  });

  final int decimalPlaces;
  final LocationFormat format;
  final bool showAccuracy;
  final bool multiline;
  final String prefix;
  final String suffix;
}

String formatLocationCoordinates(
  LocationSnapshot snapshot,
  int decimalPlaces,
  LocationFormat format,
) {
  final places = decimalPlaces.clamp(1, 6);
  if (format == LocationFormat.hemisphere) {
    final lat = _hemisphere(snapshot.latitude, places, 'N', 'S');
    final lon = _hemisphere(snapshot.longitude, places, 'E', 'W');
    return '$lat, $lon';
  }
  return '${_fixedCoordinate(snapshot.latitude, places)}, '
      '${_fixedCoordinate(snapshot.longitude, places)}';
}

String buildLocationMessage(
  LocationSnapshot snapshot,
  LocationDisplayOptions options, {
  int maxLength = 144,
}) {
  final places = options.decimalPlaces.clamp(1, 6);
  final accuracy = options.showAccuracy
      ? _formatAccuracy(snapshot.accuracyMeters)
      : null;
  String body;
  if (options.multiline) {
    final lines = <String>[];
    if (options.format == LocationFormat.hemisphere) {
      lines.add('Lat ${_hemisphere(snapshot.latitude, places, 'N', 'S')}');
      lines.add('Lon ${_hemisphere(snapshot.longitude, places, 'E', 'W')}');
    } else {
      lines.add('Lat ${_fixedCoordinate(snapshot.latitude, places)}');
      lines.add('Lon ${_fixedCoordinate(snapshot.longitude, places)}');
    }
    if (accuracy != null) {
      lines.add('Accuracy $accuracy');
    }
    body = lines.join('\n');
  } else {
    body = 'Loc ${formatLocationCoordinates(snapshot, places, options.format)}';
    if (accuracy != null) {
      body = '$body ($accuracy)';
    }
  }
  final prefix = _cleanAffix(options.prefix);
  final suffix = _cleanAffix(options.suffix);
  final full = <String>[
    if (prefix.isNotEmpty) prefix,
    body,
    if (suffix.isNotEmpty) suffix,
  ].join(' ');
  if (full.length <= maxLength) {
    return full;
  }
  if (maxLength <= 3) {
    return full.substring(0, maxLength);
  }
  return '${full.substring(0, maxLength - 3)}...';
}

String? _formatAccuracy(double? accuracy) {
  if (accuracy == null || !accuracy.isFinite || accuracy < 0) {
    return null;
  }
  if (accuracy < 1) {
    return '±<1m';
  }
  return '±${accuracy.round()}m';
}

String _hemisphere(double value, int places, String positive, String negative) {
  final absolute = value.abs().toStringAsFixed(places);
  return '$absolute°${value < 0 ? negative : positive}';
}

String _fixedCoordinate(double value, int places) {
  final formatted = value.toStringAsFixed(places);
  if (formatted.startsWith('-') && double.parse(formatted) == 0) {
    return formatted.substring(1);
  }
  return formatted;
}

String _cleanAffix(String value) {
  return value
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

abstract class LocationSource {
  Future<LocationSnapshot> read();

  void dispose() {}
}

/// Reads the current position through the native `VRClocusLocation.exe` helper.
///
/// The helper calls the Windows `Geolocator` API, which may use Wi-Fi, GPS or
/// network positioning. If Windows has no location permission or sensor, the
/// helper returns a JSON error which is surfaced to the UI.
class WindowsLocationSource extends LocationSource {
  WindowsLocationSource({this.helperPath, this.timeoutSeconds = 20});

  final String? helperPath;
  final int timeoutSeconds;

  @override
  Future<LocationSnapshot> read() async {
    final path = helperPath ?? _defaultHelperPath();
    if (!await File(path).exists()) {
      throw const LocationException(
        '找不到定位组件 VRClocusLocation.exe。请重新安装 VRClocus，或检查程序目录是否完整。',
      );
    }
    ProcessResult result;
    try {
      result = await Process.run(
        path,
        <String>['--timeout', '$timeoutSeconds'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(Duration(seconds: timeoutSeconds + 12));
    } on Object catch (error) {
      throw LocationException('启动定位组件失败：$error');
    }
    final stdout = result.stdout.toString().trim();
    Map<String, dynamic>? data;
    for (final line in stdout.split('\n').reversed) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          data = decoded.cast<String, dynamic>();
          break;
        }
      } on FormatException {
        // Try earlier lines; the helper normally prints one JSON object.
      }
    }
    if (data == null) {
      final detail = stdout.isEmpty ? result.stderr.toString().trim() : stdout;
      throw LocationException(
        detail.isEmpty
            ? '定位组件没有返回有效结果（退出码 ${result.exitCode}）。'
            : '定位组件返回了无法识别的结果：$detail',
      );
    }
    if (data['ok'] != true) {
      final message = data['error'] is String
          ? data['error'] as String
          : 'Windows 无法获取当前位置。';
      throw LocationException(message);
    }
    final latitude = _asDouble(data['latitude']);
    final longitude = _asDouble(data['longitude']);
    if (latitude == null ||
        longitude == null ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const LocationException('定位组件返回的经纬度无效。');
    }
    final accuracy = _asDouble(data['accuracyMeters']);
    final altitude = _asDouble(data['altitudeMeters']);
    final capturedRaw = data['capturedAt'] is String
        ? data['capturedAt'] as String
        : null;
    final capturedAt =
        DateTime.tryParse(capturedRaw ?? '')?.toLocal() ?? DateTime.now();
    return LocationSnapshot(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracy != null && accuracy >= 0 ? accuracy : null,
      altitudeMeters: altitude,
      positionSource: data['positionSource'] is String
          ? data['positionSource'] as String
          : 'Unknown',
      capturedAt: capturedAt,
    );
  }

  static String _defaultHelperPath() {
    final directory = File(Platform.resolvedExecutable).parent.path;
    return '$directory${Platform.pathSeparator}VRClocusLocation.exe';
  }
}

double? _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value?.toString() ?? '');
}
