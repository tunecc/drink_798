import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/wallet.dart';
import 'package:drink_water_app/core/services/alipay_service.dart';

void main() {
  group('AlipayService.parseAlipayResult', () {
    test('9000 is success', () {
      final result = AlipayService.parseAlipayResult({
        'resultStatus': '9000',
      });
      expect(result.kind, AlipayResultKind.success);
    });

    test('8000 and 6004 are processing, never success', () {
      for (final status in ['8000', '6004']) {
        final result = AlipayService.parseAlipayResult({
          'resultStatus': status,
        });
        expect(result.kind, AlipayResultKind.processing);
        expect(result.isSuccess, isFalse);
        expect(result.message, contains('确认中'));
      }
    });

    test('6001 is cancelled', () {
      final result = AlipayService.parseAlipayResult({
        'resultStatus': '6001',
      });
      expect(result.kind, AlipayResultKind.cancelled);
      expect(result.message, '已取消支付');
    });

    test('other codes fail and keep memo', () {
      final result = AlipayService.parseAlipayResult({
        'resultStatus': '4000',
        'memo': '系统繁忙',
      });
      expect(result.kind, AlipayResultKind.failed);
      expect(result.message, '支付失败：系统繁忙');
    });

    test('empty order info fails without touching the platform channel', () async {
      final result = await AlipayService().pay('');
      expect(result.kind, AlipayResultKind.failed);
      expect(result.message, '支付参数为空');
    });
  });
}
