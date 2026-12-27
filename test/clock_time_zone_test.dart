import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

void main() {
  group('ClockTimeZone fixed offsets', () {
    test('parses UTC+8 with its canonical label', () {
      final zone = ClockTimeZone.parse('UTC+8');
      final value = zone.dateTimeAt(DateTime.utc(2026, 12, 20, 4, 45, 21));

      expect(zone.label, 'UTC+8');
      expect(value.year, 2026);
      expect(value.month, 12);
      expect(value.day, 20);
      expect(value.hour, 12);
      expect(value.minute, 45);
      expect(value.second, 21);
      expect(zone.isUtc, isFalse);
    });

    test('parses fractional and negative offsets', () {
      final india = ClockTimeZone.parse('UTC+5:30');
      final indiaTime = india.dateTimeAt(DateTime.utc(2026, 12, 20, 20, 30));
      final newfoundland = ClockTimeZone.parse('UTC-3:30');
      final newfoundlandTime = newfoundland.dateTimeAt(
        DateTime.utc(2026, 1, 1, 2),
      );

      expect(india.label, 'UTC+5:30');
      expect(indiaTime.day, 21);
      expect(indiaTime.hour, 2);
      expect(indiaTime.minute, 0);
      expect(newfoundland.label, 'UTC-3:30');
      expect(newfoundlandTime.day, 31);
      expect(newfoundlandTime.hour, 22);
      expect(newfoundlandTime.minute, 30);
    });

    test('normalizes UTC aliases and bare or GMT offsets', () {
      for (final input in <String>[
        'UTC',
        'utc',
        'GMT',
        'Z',
        'UTC+0',
        'UTC-0',
        '+0',
        'GMT-00:00',
      ]) {
        final zone = ClockTimeZone.parse(input);
        expect(zone.label, 'UTC', reason: input);
        expect(zone.isUtc, isTrue, reason: input);
      }

      for (final input in <String>['+8', 'GMT+08:00']) {
        final zone = ClockTimeZone.parse(input);
        expect(zone.label, 'UTC+8', reason: input);
      }
    });

    test('accepts the UTC-12 and UTC+14 boundaries', () {
      expect(ClockTimeZone.parse('UTC-12').label, 'UTC-12');
      expect(ClockTimeZone.parse('UTC+14').label, 'UTC+14');
    });

    test('rejects invalid offsets', () {
      for (final input in <String>[
        'UTC+15',
        'UTC-12:30',
        'UTC+14:01',
        'UTC+5:60',
        'UTC+abc',
        'UTC+',
        '+14:60',
      ]) {
        expect(
          () => ClockTimeZone.parse(input),
          throwsFormatException,
          reason: input,
        );
      }
    });
  });

  group('ClockTimeZone IANA zones', () {
    test('lists sorted IANA names for selectors', () {
      final names = ClockTimeZone.ianaNames;

      expect(names, contains('Asia/Shanghai'));
      expect(names, contains('America/New_York'));
      expect(names, isNotEmpty);
      expect(names, orderedEquals(<String>[...names]..sort()));
      expect(() => names.add('Test/Zone'), throwsUnsupportedError);
    });

    test('converts an instant using Asia/Shanghai', () {
      final zone = ClockTimeZone.iana('Asia/Shanghai');
      final value = zone.dateTimeAt(DateTime.utc(2026, 12, 20, 4, 45, 21));

      expect(zone.label, 'Asia/Shanghai');
      expect(value.year, 2026);
      expect(value.month, 12);
      expect(value.day, 20);
      expect(value.hour, 12);
      expect(value.minute, 45);
      expect(value.second, 21);
    });

    test('applies daylight saving time for America/New_York', () {
      final zone = ClockTimeZone.iana('America/New_York');
      final winter = zone.dateTimeAt(DateTime.utc(2026, 1, 15, 12));
      final summer = zone.dateTimeAt(DateTime.utc(2026, 7, 15, 12));

      expect(winter.hour, 7);
      expect(summer.hour, 8);
      expect(zone.label, 'America/New_York');
    });

    test('handles the New York spring-forward transition', () {
      final zone = ClockTimeZone.iana('America/New_York');
      final before = zone.dateTimeAt(DateTime.utc(2026, 3, 8, 6, 59, 59));
      final after = zone.dateTimeAt(DateTime.utc(2026, 3, 8, 7));

      expect(before.hour, 1);
      expect(before.minute, 59);
      expect(before.second, 59);
      expect(after.hour, 3);
      expect(after.minute, 0);
      expect(after.second, 0);
    });

    test('rejects an unknown IANA name', () {
      expect(() => ClockTimeZone.iana('Mars/Olympus'), throwsFormatException);
    });
  });

  group('ClockTimeZone.parse', () {
    test('supports the host local timezone', () {
      final zone = ClockTimeZone.parse(' local ');
      final instant = DateTime.utc(2026, 12, 20, 4, 45, 21);
      final local = zone.dateTimeAt(instant);

      expect(zone.label, 'Local');
      expect(local.toUtc(), instant);
    });

    test('rejects blank, malformed, and unknown names', () {
      for (final input in <String>[
        '',
        '   ',
        'Not/AZone',
        'local+8',
        'Asia Shanghai',
      ]) {
        expect(
          () => ClockTimeZone.parse(input),
          throwsFormatException,
          reason: input,
        );
      }
    });
  });

  group('ClockTimeZone.fixedOffset', () {
    test('rejects non-minute and out-of-range offsets', () {
      expect(
        () => ClockTimeZone.fixedOffset(const Duration(seconds: 30)),
        throwsArgumentError,
      );
      expect(
        () => ClockTimeZone.fixedOffset(const Duration(hours: 15)),
        throwsArgumentError,
      );
      expect(
        () => ClockTimeZone.fixedOffset(const Duration(hours: -13)),
        throwsArgumentError,
      );
    });
  });
}
