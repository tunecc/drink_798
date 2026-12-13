import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/score_records.dart';

void main() {
  group('parseScoreOverview', () {
    test('reads validScore and totalScore', () {
      final overview = parseScoreOverview({
        'code': 0,
        'data': {
          'accScoreRsp': {'validScore': 2380, 'totalScore': 66595},
        },
      });
      expect(overview?.validScore, 2380);
      expect(overview?.totalScore, 66595);
    });

    test('falls back totalScore to validScore', () {
      final overview = parseScoreOverview({
        'code': 0,
        'data': {
          'accScoreRsp': {'validScore': 100},
        },
      });
      expect(overview?.totalScore, 100);
    });

    test('returns null on failure instead of zero score', () {
      expect(
        parseScoreOverview({'code': -99, 'msg': '登录失效'}),
        isNull,
      );
      expect(parseScoreOverview(null), isNull);
    });
  });

  group('parseScoreLogs', () {
    test('parses income and expense directions and titles', () {
      final logs = parseScoreLogs({
        'code': 0,
        'data': [
          {
            'id': '1',
            'type': 107,
            'ctime': 1700000000,
            'data': {'spend': 200, 'sn': 'bill-1'},
          },
          {
            'id': '2',
            'type': 101,
            'ctime': 1700000100,
            'score': 50,
            'msg': '签到获得',
          },
          {
            'id': '3',
            'type': 105,
            'ctime': 1700000200,
            'amount': 100,
            'msg': '积分兑换',
          },
        ],
      });

      expect(logs, isNotNull);
      expect(logs, hasLength(3));
      final expense = logs!.firstWhere((log) => log.title == '接水积分消费');
      expect(expense.points, -200);
      expect(expense.isIncome, isFalse);
      expect(expense.pointsText, '-200');
      final income = logs.firstWhere((log) => log.title == '签到获得');
      expect(income.points, 50);
      expect(income.pointsText, '+50');
      expect(logs.firstWhere((log) => log.title == '积分兑换').isIncome, isFalse);
    });

    test('direction text distinguishes 获得 and 消费', () {
      final logs = parseScoreLogs({
        'code': 0,
        'data': [
          {
            'type': 102,
            'ctime': 1700000000,
            'score': 30,
            'msg': '任务获得',
          },
          {
            'type': 102,
            'ctime': 1700000001,
            'score': 30,
            'msg': '广告消费',
          },
        ],
      });
      expect(logs![0].isIncome, isFalse);
      expect(logs[1].isIncome, isTrue);
    });

    test('failure returns null and empty list stays empty', () {
      expect(parseScoreLogs({'code': 500}), isNull);
      expect(parseScoreLogs({'code': 0, 'data': []}), isEmpty);
    });
  });

  group('parsePaymentBreakdown', () {
    Map<String, dynamic> detail({
      String id = 'bill-1',
      double payment = 0.17,
      double gift = 0.05,
      int promoType = 4,
      double discount = 0.20,
      int status = 3,
    }) {
      return {
        'code': 0,
        'data': {
          'bill': {
            'id': id,
            'type': 91,
            'cata': 6,
            'status': status,
            'payment': payment,
            'mk': {'olGift': gift},
            'promo': {'type': promoType},
            'discount': discount,
          },
        },
      };
    }

    test('splits gift, other payment and score discount', () {
      final breakdown = parsePaymentBreakdown(
        detail(),
        billId: 'bill-1',
      );
      expect(breakdown.totalMilli, 370);
      expect(breakdown.totalText, '¥0.37');
      expect(
        breakdown.parts.map((part) => '${part.label}=${part.value}'),
        [
          '钱包礼品金=¥0.05',
          '其他金额支付=¥0.12',
          '积分抵扣=200 积分 · ¥0.20',
        ],
      );
    });

    test('score-only settlement uses detail total, not zero', () {
      final breakdown = parsePaymentBreakdown(
        detail(payment: 0, gift: 0, discount: 0.32),
        billId: 'bill-1',
      );
      expect(breakdown.totalText, '¥0.32');
    });

    test('missing payment defaults to zero instead of failing', () {
      final body = detail(payment: 0, gift: 0, discount: 0.32);
      ((body['data'] as Map)['bill'] as Map).remove('payment');
      final breakdown = parsePaymentBreakdown(body, billId: 'bill-1');
      expect(breakdown.totalText, '¥0.32');
      expect(
        breakdown.parts.map((part) => '${part.label}=${part.value}'),
        ['积分抵扣=320 积分 · ¥0.32'],
      );
    });

    test('missing discount on promo bill defaults to zero', () {
      final body = detail();
      ((body['data'] as Map)['bill'] as Map).remove('discount');
      final breakdown = parsePaymentBreakdown(body, billId: 'bill-1');
      expect(breakdown.totalText, '¥0.17');
    });

    test('non-numeric explicit payment still throws', () {
      final body = detail();
      ((body['data'] as Map)['bill'] as Map)['payment'] = 'oops';
      expect(
        () => parsePaymentBreakdown(body, billId: 'bill-1'),
        throwsFormatException,
      );
    });

    test('non-promo discount is ignored', () {
      final breakdown = parsePaymentBreakdown(
        detail(discount: 5, promoType: 1),
        billId: 'bill-1',
      );
      expect(breakdown.totalMilli, 170);
    });

    test('invalid amount or mismatched bill throws', () {
      expect(
        () => parsePaymentBreakdown(
          detail(payment: -1),
          billId: 'bill-1',
        ),
        throwsFormatException,
      );
      expect(
        () => parsePaymentBreakdown(
          detail(gift: 1),
          billId: 'bill-1',
        ),
        throwsFormatException,
      );
      expect(
        () => parsePaymentBreakdown(
          detail(id: 'other'),
          billId: 'bill-1',
        ),
        throwsFormatException,
      );
      expect(
        () => parsePaymentBreakdown(
          detail(status: 1),
          billId: 'bill-1',
        ),
        throwsFormatException,
      );
    });
  });

  test('score money uses 1000 points = ¥1.00', () {
    expect(scoreMoneyText(2380), '≈¥2.38');
    expect(scoreMoneyText(66595), '≈¥66.60');
  });
}
