import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/location_sampler.dart';

LocationSnapshot _snapshot({
  double latitude = 31.23046,
  double longitude = 121.47372,
  double? accuracy = 25.4,
  String source = 'WiFi',
}) {
  return LocationSnapshot(
    latitude: latitude,
    longitude: longitude,
    accuracyMeters: accuracy,
    positionSource: source,
    capturedAt: DateTime.utc(2026, 12, 27, 8, 30),
  );
}

void main() {
  test('formats hemisphere and signed coordinates with chosen decimals', () {
    expect(
      formatLocationCoordinates(_snapshot(), 4, LocationFormat.hemisphere),
      '31.2305°N, 121.4737°E',
    );
    expect(
      formatLocationCoordinates(_snapshot(), 6, LocationFormat.decimal),
      '31.230460, 121.473720',
    );
    expect(
      formatLocationCoordinates(
        _snapshot(latitude: -33.8688, longitude: -151.2093),
        4,
        LocationFormat.hemisphere,
      ),
      '33.8688°S, 151.2093°W',
    );
  });

  test('builds the default location message with system accuracy', () {
    expect(
      buildLocationMessage(_snapshot(), const LocationDisplayOptions()),
      'Loc 31.2305°N, 121.4737°E (±25m)',
    );
    expect(
      buildLocationMessage(
        _snapshot(),
        const LocationDisplayOptions(decimalPlaces: 2),
      ),
      'Loc 31.23°N, 121.47°E (±25m)',
    );
    expect(
      buildLocationMessage(
        _snapshot(),
        const LocationDisplayOptions(showAccuracy: false),
      ),
      'Loc 31.2305°N, 121.4737°E',
    );
    expect(
      buildLocationMessage(
        _snapshot(accuracy: null, source: 'manual'),
        const LocationDisplayOptions(format: LocationFormat.decimal),
      ),
      'Loc 31.2305, 121.4737',
    );
    expect(
      buildLocationMessage(
        _snapshot(accuracy: 0.6),
        const LocationDisplayOptions(),
      ),
      'Loc 31.2305°N, 121.4737°E (±<1m)',
    );
  });

  test('builds multiline, prefix, suffix, and length-limited messages', () {
    expect(
      buildLocationMessage(
        _snapshot(),
        const LocationDisplayOptions(multiline: true),
      ),
      'Lat 31.2305°N\nLon 121.4737°E\nAccuracy ±25m',
    );
    expect(
      buildLocationMessage(
        _snapshot(),
        const LocationDisplayOptions(
          format: LocationFormat.decimal,
          multiline: true,
        ),
      ),
      'Lat 31.2305\nLon 121.4737\nAccuracy ±25m',
    );
    expect(
      buildLocationMessage(
        _snapshot(),
        const LocationDisplayOptions(prefix: '[LOC]', suffix: '#VR'),
      ),
      '[LOC] Loc 31.2305°N, 121.4737°E (±25m) #VR',
    );
    final truncated = buildLocationMessage(
      _snapshot(),
      const LocationDisplayOptions(prefix: 'P', suffix: 'S'),
      maxLength: 20,
    );
    expect(truncated.length, lessThanOrEqualTo(20));
    expect(truncated, endsWith('...'));
  });

  test('reports a missing native location helper', () async {
    await expectLater(
      WindowsLocationSource(
        helperPath: r'Z:\no-such-folder\VRClocusLocation.exe',
      ).read(),
      throwsA(
        isA<LocationException>().having(
          (error) => error.message,
          'message',
          contains('找不到定位组件'),
        ),
      ),
    );
  });

  test(
    'native helper returns plausible live location when available',
    () async {
      final helper = File(
        'build/windows/x64/runner/Release/VRClocusLocation.exe',
      );
      if (!helper.existsSync()) {
        return;
      }
      final snapshot = await WindowsLocationSource(
        helperPath: helper.path,
        timeoutSeconds: 20,
      ).read();
      expect(snapshot.latitude, inInclusiveRange(-90, 90));
      expect(snapshot.longitude, inInclusiveRange(-180, 180));
      if (snapshot.accuracyMeters != null) {
        expect(snapshot.accuracyMeters!, greaterThanOrEqualTo(0));
      }
      expect(snapshot.positionSource, isNotEmpty);
    },
  );
}
