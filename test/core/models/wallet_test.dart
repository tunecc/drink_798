import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/wallet.dart';

void main() {
  group('parseWallets', () {
    test('parses main and endpoint wallets and dedupes', () {
      final wallets = parseWallets({
        'code': 0,
        'data': {
          'aw': {
            'ep': {'id': 'ep-1', 'name': '主钱包'},
            'owner': {'id': 'owner-1'},
            'total': 12.5,
          },
          'eps': [
            {
              'ep': {'id': 'ep-2', 'name': '2栋'},
              'owner': {'id': 'owner-1'},
              'olCash': 3.2,
            },
            {
              'ep': {'id': 'ep-1', 'name': '主钱包'},
              'owner': {'id': 'owner-1'},
              'balance': 99,
            },
          ],
        },
      });
      expect(wallets, hasLength(2));
      expect(wallets!.first.endpointId, 'ep-1');
      expect(wallets.first.balance, 12.5);
      expect(wallets.first.balanceText, '¥12.50');
      expect(wallets.last.endpointId, 'ep-2');
      expect(wallets.last.balance, 3.2);
    });

    test('missing balance falls back to 0 and failure returns null', () {
      final wallets = parseWallets({
        'code': 0,
        'data': {
          'aw': {
            'ep': {'id': 'ep-1', 'name': '主钱包'},
            'owner': {'id': 'owner-1'},
          },
        },
      });
      expect(wallets!.single.balance, 0);
      expect(parseWallets({'code': -99}), isNull);
    });

    test('malformed wallet throws', () {
      expect(
        () => parseWallets({
          'code': 0,
          'data': {
            'aw': {'ep': {'id': 'ep-1'}, 'owner': {'id': 'o'}},
          },
        }),
        throwsFormatException,
      );
    });
  });

  group('parseRechargeProducts', () {
    test('parses discounted product and dedupes display key', () {
      final products = parseRechargeProducts({
        'code': 0,
        'data': [
          {
            'id': 'p1',
            'name': '充值 10 元',
            'curPrice': 9.9,
            'ogiPrice': 10.0,
            'desc': '充值10元',
          },
          {
            'id': 'p2',
            'name': '充值 10 元',
            'curPrice': 9.9,
            'ogiPrice': 10.0,
            'desc': '充值10元',
          },
        ],
      });
      expect(products, hasLength(1));
      final product = products!.single;
      expect(product.hasDiscount, isTrue);
      expect(product.priceText, '¥9.90');
      expect(product.originalPriceText, '¥10.00');
      expect(product.displayDescription, isNull);
    });

    test('keeps meaningful description', () {
      final product = parseRechargeProducts({
        'code': 0,
        'data': [
          {
            'id': 'p1',
            'name': '100元充值卡',
            'curPrice': 95,
            'desc': '到账 100 元',
          },
        ],
      })!.single;
      expect(product.displayDescription, '到账100元');
    });

    test('empty or missing data is an empty list', () {
      expect(parseRechargeProducts({'code': 0, 'data': []}), isEmpty);
      expect(parseRechargeProducts({'code': 0, 'data': null}), isEmpty);
      expect(parseRechargeProducts({'code': 500}), isNull);
    });
  });

  test('order id and payment string parse only non-empty strings', () {
    expect(parseRechargeOrderId({'code': 0, 'data': 'order-1'}), 'order-1');
    expect(parseRechargeOrderId({'code': 0, 'data': ''}), isNull);
    expect(parseRechargeOrderId({'code': 1, 'data': 'x'}), isNull);
    expect(
      parseAlipayPaymentString({'code': 0, 'data': 'alipay-order'}),
      'alipay-order',
    );
  });

  group('score exchange', () {
    test('validates fixed tiers, quantity and available score', () {
      expect(
        exchangeTotalScore(unitScore: 1000, quantity: 3, available: 5000),
        3000,
      );
      expect(
        exchangeTotalScore(unitScore: 1000, quantity: 6, available: 5000),
        isNull,
      );
      expect(
        exchangeTotalScore(unitScore: 200, quantity: 1, available: 5000),
        isNull,
      );
      expect(
        exchangeTotalScore(unitScore: 100, quantity: 0, available: 5000),
        isNull,
      );
    });

    test('request body matches API contract', () {
      expect(exchangeRequestBody(endpointId: 'ep-1', score: 3000), {
        'ep': {'id': 'ep-1'},
        'score': 3000,
        'type': 1,
      });
      expect(rechargeOrderBody(
        endpointId: 'ep-1',
        ownerId: 'owner-1',
        productId: 'product-1',
      ), {
        'cata': 1,
        'contact': {'id': 'owner-1'},
        'ep': {'id': 'ep-1'},
        'note': '钱包充值',
        'owner': {'id': 'owner-1'},
        'prds': [
          {'id': 'product-1', 'count': 1},
        ],
      });
    });

    test('available score throws on failure or missing score', () {
      expect(
        parseAvailableScore({
          'code': 0,
          'data': {'score': 5000},
        }),
        5000,
      );
      expect(
        () => parseAvailableScore({'code': 0, 'data': {}}),
        throwsFormatException,
      );
      expect(() => parseAvailableScore({'code': 1}), throwsFormatException);
    });

    test('exchange bill id and completion', () {
      expect(
        parseExchangeBillId({
          'code': 0,
          'data': {'sn': 'bill-1'},
        }),
        'bill-1',
      );
      expect(
        isExchangeCompleted({
          'code': 0,
          'data': {
            'bill': {'id': 'bill-1', 'status': 3},
          },
        }, 'bill-1'),
        isTrue,
      );
      expect(
        isExchangeCompleted({
          'code': 0,
          'data': {
            'bill': {'id': 'bill-1', 'status': 1},
          },
        }, 'bill-1'),
        isFalse,
      );
    });
  });

  group('parseRechargeBillStatus', () {
    test('accepts known statuses and validates id', () {
      expect(
        parseRechargeBillStatus({
          'code': 0,
          'data': {
            'bill': {'id': 'order-1', 'status': 3},
          },
        }, orderId: 'order-1'),
        3,
      );
      expect(
        () => parseRechargeBillStatus({
          'code': 0,
          'data': {
            'bill': {'id': 'other', 'status': 3},
          },
        }, orderId: 'order-1'),
        throwsFormatException,
      );
      expect(
        () => parseRechargeBillStatus({
          'code': 0,
          'data': {
            'bill': {'id': 'order-1', 'status': 7},
          },
        }, orderId: 'order-1'),
        throwsFormatException,
      );
    });
  });
}
