import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/wallet.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/features/wallet/wallet_controller.dart';

import 'fake_wallet_services.dart';

void main() {
  WalletController controllerFor(
    FakeWalletApiService api,
    FakeWalletAccountService accounts, {
    FakeAlipayService? alipay,
  }) {
    return WalletController(
      apiService: api,
      accountService: accounts,
      alipayService: alipay ?? FakeAlipayService(),
    );
  }

  test('missing app token sends no requests', () async {
    final api = FakeWalletApiService(walletData: walletData());
    final controller = controllerFor(
      api,
      FakeWalletAccountService(
        walletAccount(appToken: ''),
      ),
    );

    await controller.load();

    expect(controller.missingAppToken.value, isTrue);
    expect(api.walletCalls, 0);
    expect(api.scoreCalls, 0);
    expect(api.productCalls, 0);
  });

  test('loads wallets, selects the first and fetches products and score', () async {
    final api = FakeWalletApiService(
      walletData: walletData(balance: 8.5),
      score: 5000,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );

    await controller.load();

    expect(controller.missingAppToken.value, isFalse);
    expect(controller.wallets.single.endpointId, 'ep-1');
    expect(controller.selectedWalletKey.value, controller.wallets.single.identity);
    expect(controller.selectedWallet?.ownerId, 'owner-1');
    expect(controller.availableScore.value, 5000);
    expect(controller.products.single.id, 'p1');
    expect(api.walletCalls, 1);
    expect(api.scoreCalls, 1);
    expect(api.productCalls, 1);
  });

  test('wallet failure shows an error, not an empty wallet list', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      walletFailure: true,
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );

    await controller.load();

    expect(controller.walletError.value, '钱包加载失败');
    expect(controller.wallets, isEmpty);
  });

  test('retry after wallet failure loads wallets and products', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      walletFailure: true,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();
    expect(controller.wallets, isEmpty);

    api.walletFailure = false;
    await controller.retryBalances();

    expect(controller.wallets.single.identity, isNotEmpty);
    expect(controller.selectedWallet?.endpointId, 'ep-1');
    expect(controller.products.single.id, 'p1');
    expect(api.requestedEndpoints, ['ep-1']);
  });

  test('wallet change clears stale product before ordering', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
        'ep-2': [walletProduct(id: 'p2', name: '充值 20 元')],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();
    controller.selectProduct('p1');
    expect(controller.selectedProductId.value, 'p1');

    api.walletData = walletData(
      endpointId: 'ep-2',
      ownerId: 'owner-2',
      balance: 2,
    );
    await controller.retryBalances();

    expect(controller.selectedWallet?.endpointId, 'ep-2');
    expect(controller.selectedProductId.value, isNull);
    expect(controller.products.single.id, 'p2');
    expect(api.requestedEndpoints.last, 'ep-2');
  });

  test('same endpoint with different owners selects the right wallet', () async {
    final api = FakeWalletApiService(
      walletData: {
        'aw': {
          'ep': {'id': 'ep-1', 'name': '主钱包'},
          'owner': {'id': 'owner-1'},
          'total': 8.5,
        },
        'eps': [
          {
            'ep': {'id': 'ep-1', 'name': '主钱包'},
            'owner': {'id': 'owner-2'},
            'total': 3.0,
          },
        ],
      },
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();

    expect(controller.wallets, hasLength(2));
    expect(controller.selectedWallet?.ownerId, 'owner-1');
    final second = controller.wallets.last;
    expect(second.identity, isNot(controller.wallets.first.identity));

    await controller.selectWallet(second.identity);
    expect(controller.selectedWallet?.ownerId, 'owner-2');

    controller.selectProduct('p1');
    await controller.recharge();

    expect(api.lastRechargeBody?['owner'], {'id': 'owner-2'});
    expect(api.lastRechargeBody?['contact'], {'id': 'owner-2'});
  });

  test('refresh during recharge is ignored and flags recover', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final gate = Completer<ApiDataResult>();
    api.createOrderGate = gate;
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();
    controller.selectProduct('p1');

    final recharge = controller.recharge();
    await controller.refreshData();
    await controller.load();

    expect(controller.rechargeInProgress.value, isTrue);
    expect(api.walletCalls, 1, reason: '充值进行中刷新不应重发钱包请求');

    gate.complete(
      const ApiDataResult(success: true, code: 0, data: 'order-1'),
    );
    await recharge;

    expect(controller.rechargeInProgress.value, isFalse);
    expect(controller.pendingOrderId.value, 'order-1');
  });

  test('recharge creates one order and verifies status 3', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
      billStatuses: {'order-1': 3},
    );
    final alipay = FakeAlipayService(
      const AlipayOutcome(AlipayResultKind.success, '充值成功'),
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
      alipay: alipay,
    );
    await controller.load();
    controller.selectProduct('p1');

    await controller.recharge();

    expect(api.createOrderCalls, 1);
    expect(api.prepayCalls, 1);
    expect(alipay.calls, 1);
    expect(alipay.lastOrderInfo, 'alipay-order-info');
    expect(api.lastRechargeBody, {
      'cata': 1,
      'contact': {'id': 'owner-1'},
      'ep': {'id': 'ep-1'},
      'note': '钱包充值',
      'owner': {'id': 'owner-1'},
      'prds': [
        {'id': 'p1', 'count': 1},
      ],
    });
    expect(controller.pendingOrderId.value, isNull);
    expect(controller.message.value, '充值订单已付款');
    expect(api.walletCalls, 2);
    expect(api.scoreCalls, 2);
  });

  test('repeated tap during recharge creates no second order', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final gate = Completer<ApiDataResult>();
    api.createOrderGate = gate;
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();
    controller.selectProduct('p1');

    final first = controller.recharge();
    final second = controller.recharge();
    expect(controller.rechargeInProgress.value, isTrue);
    expect(api.createOrderCalls, 1);
    gate.complete(
      const ApiDataResult(success: true, code: 0, data: 'order-1'),
    );
    await Future.wait([first, second]);

    expect(api.createOrderCalls, 1);
    expect(controller.rechargeInProgress.value, isFalse);
  });

  test('cancelled payment stays pending and does not report success', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final alipay = FakeAlipayService(
      const AlipayOutcome(AlipayResultKind.cancelled, '已取消支付'),
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
      alipay: alipay,
    );
    await controller.load();
    controller.selectProduct('p1');

    await controller.recharge();

    expect(controller.message.value, contains('已取消支付'));
    expect(controller.pendingOrderId.value, 'order-1');
    expect(api.createOrderCalls, 1);
    expect(api.detailCalls, 0);
  });

  test('pending order status 4 and 9 clear, unknown status keeps pending', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
      billStatuses: {'order-1': 4},
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();
    controller.selectProduct('p1');
    await controller.recharge();
    expect(controller.pendingOrderId.value, 'order-1');

    await controller.queryPendingOrder();
    expect(controller.pendingOrderId.value, isNull);
    expect(controller.message.value, '充值付款失败，请重新发起充值');

    api.billStatuses = {'order-1': 1};
    controller.pendingOrderId.value = 'order-1';
    await controller.queryPendingOrder();
    expect(controller.pendingOrderId.value, 'order-1');
    expect(controller.message.value, contains('请勿重复充值'));
  });

  test('exchange submits once with valid total and verifies status 3', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      score: 5000,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
      exchangeSn: 'exchange-1',
      billStatuses: {'exchange-1': 3},
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();

    await controller.exchange(unitScore: 1000, quantity: 3);

    expect(api.exchangeCalls, 1);
    expect(api.lastExchangeBody, {
      'ep': {'id': 'ep-1'},
      'score': 3000,
      'type': 1,
    });
    expect(controller.message.value, '兑换已完成，¥3.00 已兑换至「主钱包」');
    expect(api.walletCalls, 2);
    expect(api.scoreCalls, 2);
  });

  test('invalid exchange quantity sends no request', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      score: 500,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();

    await controller.exchange(unitScore: 1000, quantity: 1);

    expect(api.exchangeCalls, 0);
    expect(controller.message.value, '份数无效或积分不足，请重新选择');
  });

  test('score failure blocks exchange instead of treating score as zero', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      scoreFailure: true,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();

    expect(controller.availableScore.value, isNull);
    expect(controller.scoreError.value, '可用积分加载失败');

    await controller.exchange(unitScore: 100, quantity: 1);
    expect(api.exchangeCalls, 0);
    expect(controller.message.value, '可用积分加载失败，不能提交兑换');
  });

  test('unclear exchange result warns without a second submission', () async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      score: 5000,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
      exchangeSn: 'exchange-1',
    );
    final controller = controllerFor(
      api,
      FakeWalletAccountService(walletAccount()),
    );
    await controller.load();

    await controller.exchange(unitScore: 100, quantity: 1);

    expect(api.exchangeCalls, 1);
    expect(controller.message.value, contains('兑换结果待确认'));
    expect(controller.message.value, contains('勿重复兑换'));
  });
}
