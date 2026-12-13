import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/water_estimate.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/features/records/score_records_controller.dart';

import 'fake_score_records_services.dart';

void main() {
  final now = DateTime(2026, 12, 13, 12);

  ScoreRecordsController controllerFor(
    FakeRecordsApiService api,
    FakeRecordsAccountService accountService, {
    WaterEstimate estimate = const WaterEstimate(),
  }) {
    return ScoreRecordsController(
      apiService: api,
      accountService: accountService,
      estimateStore: FakeEstimateStore(estimate),
      clock: () => now,
    );
  }

  test('loads each account independently with score and bills', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 2380, 'totalScore': 66595},
        },
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
      scoreLogs: {
        'main-a': [
          {
            'id': 'log-a',
            'type': 107,
            'ctime': now.millisecondsSinceEpoch ~/ 1000,
            'data': {'spend': 200, 'sn': 'bill-a1'},
          },
        ],
        'main-b': const [],
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-a1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0.12,
            ),
          ],
        },
      },
    );
    final accountService = FakeRecordsAccountService(
      accounts: [
        recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a'),
        recordsAccount(id: 'b', token: 'main-b', appToken: 'app-b'),
      ],
    );

    final controller = controllerFor(api, accountService);
    await controller.load();

    expect(controller.states, hasLength(2));
    final a = controller.states.first;
    expect(a.overview?.validScore, 2380);
    expect(a.overview?.totalScore, 66595);
    expect(a.logs.single.points, -200);
    expect(a.bills.single.billId, 'bill-a1');
    expect(a.consumptionSummary?.today.totalMilli, 120);
    final b = controller.states.last;
    expect(b.overview?.validScore, 100);
    expect(b.bills, isEmpty);
    expect(b.billsLoaded, isTrue);
    expect(api.billCalls['app-b'], 1);
  });

  test('falls back to appToken for scores when the main token is missing', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'app-a': {
          'accScoreRsp': {'validScore': 88},
        },
      },
      scoreLogs: {
        'app-a': [
          {
            'id': 'log-a',
            'type': 107,
            'ctime': now.millisecondsSinceEpoch ~/ 1000,
            'data': {'spend': 100, 'sn': 'bill-a1'},
          },
        ],
      },
      billPages: {
        'app-a': {
          0: [recordsBill(id: 'bill-a1', at: DateTime(2026, 12, 13, 9))],
        },
      },
    );
    final accountService = FakeRecordsAccountService(
      accounts: [recordsAccount(id: 'a', token: '', appToken: 'app-a')],
    );

    final controller = controllerFor(api, accountService);
    await controller.load();

    final state = controller.states.single;
    expect(state.overview?.validScore, 88);
    expect(state.logs.single.points, -100);
    expect(state.bills.single.billId, 'bill-a1');
    expect(api.overviewCalls['app-a'], 1);
    expect(api.billCalls['app-a'], 1);
  });

  test('no local accounts sends no requests', () async {
    final api = FakeRecordsApiService();
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(accounts: const []),
    );

    await controller.load();

    expect(controller.noAccounts.value, isTrue);
    expect(controller.states, isEmpty);
    expect(api.overviewCalls, isEmpty);
    expect(api.billCalls, isEmpty);
  });

  test('account without app token does not request bills or fake empty', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: '')],
      ),
    );

    await controller.load();

    final state = controller.states.single;
    expect(state.hasAppToken, isFalse);
    expect(state.billsLoaded, isFalse);
    expect(state.consumptionSummary, isNull);
    expect(state.billsMessage, '完成设备登录后可查看接水记录');
    expect(api.billCalls, isEmpty);
  });

  test('score failure is unavailable, not zero, and does not block other accounts', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-b': {
          'accScoreRsp': {'validScore': 20},
        },
      },
      overviewFailureFor: {'main-a'},
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [
          recordsAccount(id: 'a', token: 'main-a', appToken: ''),
          recordsAccount(id: 'b', token: 'main-b', appToken: ''),
        ],
      ),
    );

    await controller.load();

    final a = controller.states.first;
    expect(a.overview, isNull);
    expect(a.overviewFailed, isTrue);
    expect(a.loggedOut, isTrue);
    expect(a.scoreMessage, '登录已失效，请重新检测账号');
    expect(controller.states.last.overview?.validScore, 20);
  });

  test('paginates bills, dedupes ids and updates summary', () async {
    final firstPage = List.generate(
      20,
      (index) => recordsBill(
        id: 'bill-$index',
        at: DateTime(2026, 12, 13, 9).subtract(Duration(minutes: index)),
        payment: 0.01,
      ),
    );
    final secondPage = [
      recordsBill(
        id: 'bill-0',
        at: DateTime(2026, 12, 13, 9),
        payment: 0.01,
      ),
      recordsBill(
        id: 'bill-20',
        at: DateTime(2026, 12, 12, 9),
        payment: 0.02,
      ),
    ];
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
      billPages: {
        'app-a': {0: firstPage, 1: secondPage},
      },
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a')],
      ),
    );

    await controller.load();
    var state = controller.states.single;
    expect(state.bills, hasLength(20));
    expect(state.hasMore, isTrue);
    expect(state.consumptionSummary?.today.totalMilli, 200);

    await controller.loadMore('a');

    state = controller.states.single;
    expect(state.bills, hasLength(21));
    expect(state.bills.where((bill) => bill.billId == 'bill-0'), hasLength(1));
    expect(state.hasMore, isFalse);
    expect(state.consumptionSummary?.today.totalMilli, 200);
    expect(state.consumptionSummary?.month.totalMilli, 220);
    expect(api.billCalls['app-a'], 2);
  });

  test('payment detail verifies bill and updates total and summary', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0,
            ),
          ],
        },
      },
      billDetails: {
        'bill-1': {
          'id': 'bill-1',
          'type': 91,
          'cata': 6,
          'status': 3,
          'payment': 0,
          'promo': {'type': 4},
          'discount': 0.32,
        },
      },
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a')],
      ),
    );
    await controller.load();
    expect(
      controller.states.single.payments['bill-1']?.totalText,
      '¥0.32',
      reason: '列表加载后应自动补齐支付明细',
    );
    expect(controller.states.single.consumptionSummary?.today.totalMilli, 320);

    await controller.loadPaymentDetail('a', 'bill-1');

    final state = controller.states.single;
    expect(state.payments['bill-1']?.totalText, '¥0.32');
    expect(api.billDetailCalls['bill-1'], 'app-a');
    expect(state.consumptionSummary?.today.totalMilli, 320);
  });

  test('payment detail failure exposes retry, not a wrong amount', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0.12,
            ),
          ],
        },
      },
      detailFailures: {'bill-1'},
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a')],
      ),
    );
    await controller.load();
    expect(controller.states.single.consumptionSummary, isNull);

    await controller.loadPaymentDetail('a', 'bill-1');

    final state = controller.states.single;
    expect(state.payments, isEmpty);
    expect(state.paymentErrors['bill-1'], '支付明细获取失败');
    expect(state.consumptionSummary, isNull);

    api.detailFailures.clear();
    await controller.loadPaymentDetail('a', 'bill-1');

    final retried = controller.states.single;
    expect(retried.payments['bill-1']?.totalText, '¥0.12');
    expect(retried.paymentErrors, isEmpty);
    expect(retried.consumptionSummary?.today.totalMilli, 120);
  });

  test('account switch discards stale responses', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 99},
        },
      },
    );
    final gate = Completer<ApiDataResult>();
    api.overviewGate = gate;
    api.overviewGateToken = 'main-a';
    final accountService = FakeRecordsAccountService(
      accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: '')],
    );
    final controller = controllerFor(api, accountService);

    final loading = controller.load();
    await Future<void>.delayed(Duration.zero);
    accountService.epoch = 1;
    accountService.accountId = 'b';
    gate.complete(
      const ApiDataResult(
        success: true,
        code: 0,
        data: {
          'accScoreRsp': {'validScore': 99},
        },
      ),
    );
    await loading;

    expect(controller.states.single.overview, isNull);
    expect(controller.states.single.scoreMessage, isNot('99'));
  });

  test('estimate changes the per-account water figures', () async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0.16,
            ),
          ],
        },
      },
    );
    final controller = controllerFor(
      api,
      FakeRecordsAccountService(
        accounts: [recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a')],
      ),
      estimate: const WaterEstimate(amountYuan: 0.20, volumeMl: 1000),
    );

    await controller.load();

    expect(
      controller.states.single.consumptionSummary?.today.waterMillilitres,
      800,
    );
    expect(controller.estimate.value.volumeMl, 1000);
  });
}
