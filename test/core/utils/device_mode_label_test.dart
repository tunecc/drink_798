import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/utils/device_mode_label.dart';

void main() {
  group('deviceModeLabel', () {
    test('maps the mode codes decoded from the official APK', () {
      expect(deviceModeLabel(11), '脱水');
      expect(deviceModeLabel(12), '快洗');
      expect(deviceModeLabel(13), '标准');
      expect(deviceModeLabel(14), '大物');
      expect(deviceModeLabel(81), '加时');
      expect(deviceModeLabel(82), '快烘');
      expect(deviceModeLabel(83), '标准');
      expect(deviceModeLabel(84), '大物');
      expect(deviceModeLabel(91), '脱水');
      expect(deviceModeLabel(92), '快洗');
      expect(deviceModeLabel(93), '标准');
      expect(deviceModeLabel(94), '精洗');
      expect(deviceModeLabel(101), '查询工单、取件');
      expect(deviceModeLabel(62), '自助消费机登录');
    });

    test('keeps unknown codes visible', () {
      expect(deviceModeLabel(999), '模式 999');
      expect(deviceModeLabel(-1), '模式 -1');
    });
  });
}
