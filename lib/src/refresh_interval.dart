const int _maxIntervalDays = 365;
const int _secondsPerDay = 24 * 60 * 60;

final RegExp _intervalPattern = RegExp(r'^(\d+)([smh])$', caseSensitive: false);

/// Parses a refresh interval such as `1s`, `30s`, `5m`, or `1h`.
///
/// The value must be a positive integer followed by seconds (`s`), minutes
/// (`m`), or hours (`h`). The maximum accepted interval is 365 days. Throws
/// [FormatException] for invalid input.
Duration parseRefreshInterval(String input) {
  final value = input.trim();
  final match = _intervalPattern.firstMatch(value);
  if (match == null) {
    throw const FormatException('刷新间隔格式无效：请使用正整数加 s、m 或 h，例如 1s、30s、5m、1h。');
  }

  final amount = int.tryParse(match.group(1)!);
  if (amount == null || amount <= 0) {
    throw const FormatException('刷新间隔必须是大于 0 的整数，例如 1s、30s、5m、1h。');
  }

  final unitSeconds = switch (match.group(2)!.toLowerCase()) {
    's' => 1,
    'm' => 60,
    'h' => 3600,
    _ => throw StateError('Unreachable interval unit'),
  };
  final maxSeconds = _maxIntervalDays * _secondsPerDay;
  if (amount > maxSeconds ~/ unitSeconds) {
    throw const FormatException('刷新间隔不能超过 365 天。');
  }
  return Duration(seconds: amount * unitSeconds);
}

/// Formats [interval] with the largest whole unit among hours, minutes, and
/// seconds. For example, `60s` becomes `1m`.
String formatRefreshInterval(Duration interval) {
  final totalSeconds = interval.inSeconds;
  if (totalSeconds > 0 && totalSeconds % 3600 == 0) {
    return '${totalSeconds ~/ 3600}h';
  }
  if (totalSeconds > 0 && totalSeconds % 60 == 0) {
    return '${totalSeconds ~/ 60}m';
  }
  return '${totalSeconds}s';
}
