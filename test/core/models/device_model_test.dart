import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/device_model.dart';

void main() {
  group('DeviceModel.fromJson', () {
    test('keeps details parsed from the master summary', () {
      final device = DeviceModel.fromJson({
        'id': '101',
        'name': '1栋101',
        'address': '广东省深圳市南山区科技园1栋',
        'memo': '一楼大厅',
        'unit': '升',
        'status': 1,
        'geneStatus': 99,
        'parts': [
          {'name': '常温', 'rate': 0.2, 'mode': 13},
          {'name': '热水', 'rate': 0.35, 'mode': 92},
        ],
      });

      expect(device.address, '广东省深圳市南山区科技园1栋');
      expect(device.memo, '一楼大厅');
      expect(device.unit, '升');
      expect(device.status, 1);
      expect(device.geneStatus, 99);
      expect(device.parts.map((part) => part.name), ['常温', '热水']);
      expect(device.hasParts, isTrue);
    });

    test('a summary without detail fields stays usable', () {
      final device = DeviceModel.fromJson({'id': '1', 'name': '1栋101'});

      expect(device.memo, isNull);
      expect(device.address, isNull);
      expect(device.unit, isNull);
      expect(device.status, DeviceModel.unknownStatus);
      expect(device.geneStatus, DeviceModel.unknownStatus);
      expect(device.parts, isEmpty);
      expect(device.hasParts, isFalse);
      expect(device.statusLabel, '未知');
    });

    test('ignores non-map parts instead of failing', () {
      final device = DeviceModel.fromJson({
        'id': '1',
        'name': '1栋101',
        'parts': [
          'oops',
          42,
          {'name': '常温', 'rate': 0.2, 'mode': 13},
        ],
      });

      expect(device.parts, hasLength(1));
      expect(device.parts.single.name, '常温');
    });
  });

  group('DeviceModel presentation', () {
    test('displayName prefers the local note', () {
      final device = DeviceModel(id: '1', name: '1栋101');
      expect(device.displayName, '1-101');

      device.note = '办公室';
      expect(device.displayName, '办公室');
    });

    test('statusLabel distinguishes offline, disabled and online', () {
      expect(DeviceModel(id: '1', name: 'a', status: 0).statusLabel, '离线');
      expect(
        DeviceModel(id: '1', name: 'a', status: 1, geneStatus: 98).statusLabel,
        '已禁用',
      );
      expect(
        DeviceModel(id: '1', name: 'a', status: 1, geneStatus: 99).statusLabel,
        '在线',
      );
    });
  });
}
