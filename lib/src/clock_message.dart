import 'clock_time_zone.dart';

final ClockTimeZone _defaultTimeZone = ClockTimeZone.fixedOffset(
  const Duration(hours: 8),
);

/// The amount of detail included in each time field.
enum ClockPrecision { date, hour, minute, second }

/// Formats [instant] as a single VRChat chatbox line.
///
/// [timeZone] selects the primary clock and defaults to UTC+8. The leading date
/// is that zone's calendar date. Both times come from the same instant, so a
/// message can never straddle a second boundary.
///
/// [showUtc] adds a separate UTC time field, [showDate] controls the leading
/// date, and [precision] limits every time field. With [ClockPrecision.date],
/// only the primary zone's date is returned and [showDate] must be true.
String formatClockMessage(
  DateTime instant, {
  ClockTimeZone? timeZone,
  bool showUtc = true,
  bool showDate = true,
  ClockPrecision precision = ClockPrecision.second,
}) {
  final zone = timeZone ?? _defaultTimeZone;
  final primary = zone.dateTimeAt(instant);

  if (precision == ClockPrecision.date) {
    if (!showDate) {
      throw ArgumentError.value(
        showDate,
        'showDate',
        'must be true when precision is ClockPrecision.date',
      );
    }
    return _formatDate(primary);
  }

  final parts = <String>[];
  if (showDate) {
    parts.add(_formatDate(primary));
  }
  if (showUtc) {
    parts.add('UTC ${_formatTime(instant.toUtc(), precision)}');
  }

  // When UTC is both the primary zone and the explicit UTC field, show it once.
  if (!(zone.isUtc && showUtc)) {
    parts.add('${zone.label} ${_formatTime(primary, precision)}');
  }
  return parts.join(' | ');
}

String _formatDate(DateTime value) {
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String _formatTime(DateTime value, ClockPrecision precision) {
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  final second = value.second.toString().padLeft(2, '0');
  return switch (precision) {
    ClockPrecision.hour => hour,
    ClockPrecision.minute => '$hour:$minute',
    ClockPrecision.second => '$hour:$minute:$second',
    ClockPrecision.date => throw StateError(
      'Date precision has no time fields',
    ),
  };
}
