import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

void main() {
  group('parseRefreshInterval', () {
    test('parses seconds, minutes, and hours', () {
      expect(parseRefreshInterval('1s'), const Duration(seconds: 1));
      expect(parseRefreshInterval('30s'), const Duration(seconds: 30));
      expect(parseRefreshInterval('5m'), const Duration(minutes: 5));
      expect(parseRefreshInterval('2h'), const Duration(hours: 2));
    });

    test('is case-insensitive and trims surrounding whitespace', () {
      expect(parseRefreshInterval('  15S  '), const Duration(seconds: 15));
      expect(parseRefreshInterval('3M'), const Duration(minutes: 3));
      expect(parseRefreshInterval('1H'), const Duration(hours: 1));
    });

    test('accepts exactly 365 days and rejects anything longer', () {
      expect(parseRefreshInterval('8760h'), const Duration(days: 365));
      expect(parseRefreshInterval('525600m'), const Duration(days: 365));
      expect(parseRefreshInterval('31536000s'), const Duration(days: 365));

      for (final input in <String>['8761h', '525601m', '31536001s']) {
        expect(
          () => parseRefreshInterval(input),
          throwsFormatException,
          reason: input,
        );
      }
    });

    test('rejects malformed, zero, and negative intervals', () {
      for (final input in <String>[
        '',
        '1',
        '0s',
        '0m',
        '0h',
        '-1s',
        '1.5s',
        '1d',
        'ms',
        '5 m',
        'abc',
      ]) {
        expect(
          () => parseRefreshInterval(input),
          throwsFormatException,
          reason: input,
        );
      }
    });
  });

  group('formatRefreshInterval', () {
    test('uses the largest whole unit', () {
      expect(formatRefreshInterval(const Duration(seconds: 1)), '1s');
      expect(formatRefreshInterval(const Duration(seconds: 30)), '30s');
      expect(formatRefreshInterval(const Duration(seconds: 60)), '1m');
      expect(formatRefreshInterval(const Duration(minutes: 5)), '5m');
      expect(formatRefreshInterval(const Duration(seconds: 3600)), '1h');
      expect(formatRefreshInterval(const Duration(hours: 2)), '2h');
    });

    test('keeps seconds when a minute is not whole', () {
      expect(formatRefreshInterval(const Duration(seconds: 90)), '90s');
      expect(formatRefreshInterval(const Duration(seconds: 3601)), '3601s');
    });
  });
}
