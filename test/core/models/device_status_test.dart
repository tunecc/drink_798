import 'package:drink_water_app/core/models/device_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeviceStatus.isRunning', () {
    test('treats every non-idle online status as running', () {
      expect(
        const DeviceStatus(deviceStatus: 1, geneStatus: 0).isRunning,
        isTrue,
        reason: 'geneStatus 0 是真实状态值，不能当成空闲',
      );
      expect(
        const DeviceStatus(deviceStatus: 1, geneStatus: 1).isRunning,
        isTrue,
      );
      expect(
        const DeviceStatus(deviceStatus: 1, geneStatus: 50).isRunning,
        isTrue,
      );
    });

    test('excludes idle, disabled, offline and parse sentinels', () {
      expect(
        const DeviceStatus(deviceStatus: 1, geneStatus: 99).isRunning,
        isFalse,
      );
      expect(
        const DeviceStatus(deviceStatus: 1, geneStatus: 98).isRunning,
        isFalse,
      );
      expect(
        const DeviceStatus(deviceStatus: 0, geneStatus: 1).isRunning,
        isFalse,
      );
      expect(
        const DeviceStatus(deviceStatus: -1, geneStatus: -1).isRunning,
        isFalse,
      );
    });
  });
}
