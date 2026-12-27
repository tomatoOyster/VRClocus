import 'package:test/test.dart';
import 'package:vrc_clock/vrc_clock.dart';

void main() {
  group('formatClockMessage defaults', () {
    test('formats UTC and UTC+8 times from the same instant', () {
      final instant = DateTime.utc(2026, 12, 20, 4, 45, 21);

      expect(
        formatClockMessage(instant),
        '2026-12-20 | UTC 04:45:21 | UTC+8 12:45:21',
      );
    });

    test('zero-pads every date and time field', () {
      final instant = DateTime.utc(2026, 1, 2, 3, 4, 5);

      expect(
        formatClockMessage(instant),
        '2026-01-02 | UTC 03:04:05 | UTC+8 11:04:05',
      );
    });

    test('uses the UTC+8 calendar date across a UTC day boundary', () {
      final instant = DateTime.utc(2026, 12, 19, 16, 30, 7);

      expect(
        formatClockMessage(instant),
        '2026-12-20 | UTC 16:30:07 | UTC+8 00:30:07',
      );
    });

    test('rolls the UTC+8 date over exactly at UTC 16:00', () {
      expect(
        formatClockMessage(DateTime.utc(2026, 12, 20, 15, 59, 59)),
        '2026-12-20 | UTC 15:59:59 | UTC+8 23:59:59',
      );
      expect(
        formatClockMessage(DateTime.utc(2026, 12, 20, 16)),
        '2026-12-21 | UTC 16:00:00 | UTC+8 00:00:00',
      );
    });

    test('treats local and UTC DateTime values as the same instant', () {
      final utc = DateTime.utc(2026, 7, 1, 23, 59, 59);

      expect(formatClockMessage(utc.toLocal()), formatClockMessage(utc));
    });

    test('stays within the VRChat limit and uses ASCII only', () {
      final message = formatClockMessage(DateTime.utc(2026, 12, 20, 4, 45, 21));

      expect(message.length, 42);
      expect(message.length, lessThanOrEqualTo(maxChatboxCharacters));
      expect(message.codeUnits.every((unit) => unit <= 0x7f), isTrue);
    });
  });

  group('formatClockMessage display controls', () {
    final instant = DateTime.utc(2026, 12, 20, 4, 45, 21);

    test('can hide UTC', () {
      expect(
        formatClockMessage(instant, showUtc: false),
        '2026-12-20 | UTC+8 12:45:21',
      );
    });

    test('can hide the date', () {
      expect(
        formatClockMessage(instant, showDate: false),
        'UTC 04:45:21 | UTC+8 12:45:21',
      );
    });

    test('can hide both UTC and the date', () {
      expect(
        formatClockMessage(instant, showUtc: false, showDate: false),
        'UTC+8 12:45:21',
      );
    });

    test('supports minute precision', () {
      expect(
        formatClockMessage(instant, precision: ClockPrecision.minute),
        '2026-12-20 | UTC 04:45 | UTC+8 12:45',
      );
    });

    test('supports hour precision', () {
      expect(
        formatClockMessage(instant, precision: ClockPrecision.hour),
        '2026-12-20 | UTC 04 | UTC+8 12',
      );
    });

    test('supports date-only precision', () {
      expect(
        formatClockMessage(
          instant,
          precision: ClockPrecision.date,
          showUtc: false,
        ),
        '2026-12-20',
      );
    });

    test('rejects date-only precision when the date is hidden', () {
      expect(
        () => formatClockMessage(
          instant,
          showDate: false,
          precision: ClockPrecision.date,
        ),
        throwsArgumentError,
      );
    });

    test('uses the selected timezone label and calendar date', () {
      final tokyo = ClockTimeZone.parse('Asia/Tokyo');
      final lateUtc = DateTime.utc(2026, 12, 20, 20, 30, 5);

      expect(
        formatClockMessage(lateUtc, timeZone: tokyo),
        '2026-12-21 | UTC 20:30:05 | Asia/Tokyo 05:30:05',
      );
    });

    test('applies precision and visibility to a custom timezone', () {
      final kolkata = ClockTimeZone.parse('Asia/Kolkata');

      expect(
        formatClockMessage(
          instant,
          timeZone: kolkata,
          showUtc: false,
          showDate: false,
          precision: ClockPrecision.minute,
        ),
        'Asia/Kolkata 10:15',
      );
    });

    test('does not duplicate UTC when UTC is also the primary timezone', () {
      final utc = ClockTimeZone.parse('UTC');

      expect(
        formatClockMessage(instant, timeZone: utc),
        '2026-12-20 | UTC 04:45:21',
      );
      expect(
        formatClockMessage(instant, timeZone: utc, showUtc: false),
        '2026-12-20 | UTC 04:45:21',
      );
    });
  });
}
