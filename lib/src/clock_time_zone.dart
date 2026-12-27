import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

bool _timeZoneDataInitialized = false;
List<String>? _cachedIanaNames;

/// A time zone used for the primary clock.
class ClockTimeZone {
  ClockTimeZone._iana(tz.Location location)
    : label = location.name,
      _location = location,
      _fixedOffset = null;

  ClockTimeZone._fixedOffset(Duration offset)
    : label = _formatOffsetLabel(offset),
      _location = null,
      _fixedOffset = offset;

  ClockTimeZone._local()
    : label = 'Local',
      _location = null,
      _fixedOffset = null;

  /// Looks up an IANA time zone such as `Asia/Shanghai`.
  ///
  /// The bundled IANA database is initialized on first use. Throws
  /// [FormatException] when [name] is not present in that database.
  factory ClockTimeZone.iana(String name) {
    _ensureTimeZoneData();
    try {
      return ClockTimeZone._iana(tz.getLocation(name));
    } on tz.LocationNotFoundException {
      throw FormatException(
        '未知时区 "$name"。请使用 IANA 名称（如 Asia/Shanghai）、'
        '固定偏移（如 UTC+8）或 local。',
      );
    }
  }

  /// Creates a fixed-offset zone such as UTC+5:30.
  ///
  /// Offsets must be a whole number of minutes and fall between UTC-12:00 and
  /// UTC+14:00. Throws [ArgumentError] otherwise.
  factory ClockTimeZone.fixedOffset(Duration offset) {
    if (offset.inMicroseconds % Duration.microsecondsPerMinute != 0) {
      throw ArgumentError.value(
        offset,
        'offset',
        'must be a whole number of minutes',
      );
    }
    final minutes = offset.inMinutes;
    if (minutes < -12 * 60 || minutes > 14 * 60) {
      throw ArgumentError.value(
        offset,
        'offset',
        'must be between UTC-12:00 and UTC+14:00',
      );
    }
    return ClockTimeZone._fixedOffset(offset);
  }

  /// Creates a zone that follows the host operating system's local time.
  factory ClockTimeZone.local() => ClockTimeZone._local();

  /// Sorted IANA zone names from the bundled time zone database.
  static List<String> get ianaNames {
    _ensureTimeZoneData();
    return _cachedIanaNames ??= List<String>.unmodifiable(
      tz.timeZoneDatabase.locations.keys.toList()..sort(),
    );
  }

  /// Parses an IANA name, a fixed offset, `local`, or a UTC alias.
  ///
  /// Accepted UTC forms include `UTC`, `GMT`, `Z`, `UTC+8`, `UTC-05:30`,
  /// `GMT+8`, and `+8`. Throws [FormatException] for invalid input.
  factory ClockTimeZone.parse(String input) {
    final value = input.trim();
    if (value.isEmpty) {
      throw const FormatException('时区不能为空。');
    }

    final lower = value.toLowerCase();
    if (lower == 'local') {
      return ClockTimeZone.local();
    }
    if (lower == 'utc' || lower == 'gmt' || lower == 'z') {
      return ClockTimeZone.fixedOffset(Duration.zero);
    }

    final match = _offsetPattern.firstMatch(value);
    if (match != null) {
      final sign = match.group(1) == '-' ? -1 : 1;
      final hours = int.parse(match.group(2)!);
      final minutes = match.group(3) == null ? 0 : int.parse(match.group(3)!);
      if (minutes >= 60) {
        throw FormatException('无效的 UTC 偏移 "$value"：分钟必须在 00 到 59 之间。');
      }
      final totalMinutes = sign * (hours * 60 + minutes);
      if (totalMinutes < -12 * 60 || totalMinutes > 14 * 60) {
        throw FormatException('无效的 UTC 偏移 "$value"：范围是 UTC-12:00 到 UTC+14:00。');
      }
      return ClockTimeZone.fixedOffset(Duration(minutes: totalMinutes));
    }

    return ClockTimeZone.iana(value);
  }

  static final RegExp _offsetPattern = RegExp(
    r'^(?:UTC|GMT)?([+-])(\d{1,2})(?::(\d{2}))?$',
    caseSensitive: false,
  );

  /// The label placed before the primary time in a chatbox message.
  final String label;
  final tz.Location? _location;
  final Duration? _fixedOffset;

  /// Whether this is the canonical UTC zone.
  bool get isUtc => label == 'UTC';

  /// Converts [instant] to wall-clock fields in this time zone.
  DateTime dateTimeAt(DateTime instant) {
    final location = _location;
    if (location != null) {
      return tz.TZDateTime.from(instant, location);
    }
    final offset = _fixedOffset;
    if (offset != null) {
      return instant.toUtc().add(offset);
    }
    return instant.toLocal();
  }

  @override
  String toString() => label;
}

void _ensureTimeZoneData() {
  if (_timeZoneDataInitialized) {
    return;
  }
  tz_data.initializeTimeZones();
  _timeZoneDataInitialized = true;
}

String _formatOffsetLabel(Duration offset) {
  if (offset == Duration.zero) {
    return 'UTC';
  }
  final sign = offset.isNegative ? '-' : '+';
  final absolute = offset.abs();
  final hours = absolute.inHours;
  final minutes = absolute.inMinutes.remainder(60);
  final suffix = minutes == 0 ? '' : ':${minutes.toString().padLeft(2, '0')}';
  return 'UTC$sign$hours$suffix';
}
