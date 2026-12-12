import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/device_part.dart';

void main() {
  group('DevicePart.fromJson', () {
    test('parses the official DevicePartInfo fields', () {
      final part = DevicePart.fromJson({
        'name': '热水',
        'rate': 0.35,
        'mode': 92,
        'maxT': 1800,
        'whetherOrNotToCheck': true,
      });

      expect(part.name, '热水');
      expect(part.rate, 0.35);
      expect(part.mode, 92);
      expect(part.maxT, 1800);
      expect(part.whetherOrNotToCheck, isTrue);
    });

    test('missing fields fall back to neutral values', () {
      final part = DevicePart.fromJson({});

      expect(part.name, isEmpty);
      expect(part.rate, 0);
      expect(part.mode, DevicePart.unknownInt);
      expect(part.maxT, DevicePart.unknownInt);
      expect(part.whetherOrNotToCheck, isFalse);
    });

    test('accepts numeric strings and 0/1 booleans', () {
      final part = DevicePart.fromJson({
        'name': 123,
        'rate': '0.5',
        'mode': '13',
        'maxT': '600',
        'whetherOrNotToCheck': 1,
      });

      expect(part.name, '123');
      expect(part.rate, 0.5);
      expect(part.mode, 13);
      expect(part.maxT, 600);
      expect(part.whetherOrNotToCheck, isTrue);
    });

    test('unparseable values do not throw', () {
      final part = DevicePart.fromJson({
        'name': null,
        'rate': 'abc',
        'mode': 'x',
        'maxT': <String>[],
        'whetherOrNotToCheck': <String>[],
      });

      expect(part.name, isEmpty);
      expect(part.rate, 0);
      expect(part.mode, DevicePart.unknownInt);
      expect(part.maxT, DevicePart.unknownInt);
      expect(part.whetherOrNotToCheck, isFalse);
    });
  });
}
