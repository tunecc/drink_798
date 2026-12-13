import 'dart:async';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/wallet.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/alipay_service.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';

class FakeWalletApiService extends DrinkApiService {
  FakeWalletApiService({
    required this.walletData,
    this.score = 5000,
    this.productsByEndpoint = const {},
    this.orderId = 'order-1',
    this.paymentString = 'alipay-order-info',
    this.exchangeSn = 'exchange-bill-1',
    this.billStatuses = const {},
    this.scoreFailure = false,
    this.walletFailure = false,
    this.createOrderFailure = false,
    this.exchangeFailure = false,
  }) : super.test();

  Object? walletData;
  int? score;
  Map<String, List<Map<String, dynamic>>> productsByEndpoint;
  String? orderId;
  String? paymentString;
  String? exchangeSn;
  Map<String, int> billStatuses;
  bool scoreFailure;
  bool walletFailure;
  bool createOrderFailure;
  bool exchangeFailure;

  int walletCalls = 0;
  int scoreCalls = 0;
  int productCalls = 0;
  int createOrderCalls = 0;
  int prepayCalls = 0;
  int exchangeCalls = 0;
  int detailCalls = 0;
  final List<String> requestedEndpoints = [];
  Map<String, dynamic>? lastRechargeBody;
  Map<String, dynamic>? lastExchangeBody;
  Completer<ApiDataResult>? createOrderGate;

  @override
  Future<ApiDataResult> walletOwnerForToken(String appToken) async {
    walletCalls++;
    if (walletFailure) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '钱包加载失败',
      );
    }
    return ApiDataResult(success: true, code: 0, data: walletData);
  }

  @override
  Future<ApiDataResult> appScoreForToken(String appToken) async {
    scoreCalls++;
    if (scoreFailure) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '可用积分加载失败',
      );
    }
    return ApiDataResult(
      success: true,
      code: 0,
      data: {'score': score},
    );
  }

  @override
  Future<ApiDataResult> rechargeProductsForToken(
    String appToken,
    String endpointId,
  ) async {
    productCalls++;
    requestedEndpoints.add(endpointId);
    final products =
        productsByEndpoint[endpointId] ?? const <Map<String, dynamic>>[];
    return ApiDataResult(success: true, code: 0, data: products);
  }

  @override
  Future<ApiDataResult> createRechargeOrderForToken(
    String appToken,
    Map<String, dynamic> body,
  ) async {
    createOrderCalls++;
    lastRechargeBody = body;
    if (createOrderGate != null) return createOrderGate!.future;
    if (createOrderFailure) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '订单创建失败',
      );
    }
    return ApiDataResult(success: true, code: 0, data: orderId);
  }

  @override
  Future<ApiDataResult> prepayAlipayForToken(
    String appToken,
    String orderId,
  ) async {
    prepayCalls++;
    return ApiDataResult(success: true, code: 0, data: paymentString);
  }

  @override
  Future<ApiDataResult> billDetailForToken(
    String appToken,
    String billId,
  ) async {
    detailCalls++;
    final status = billStatuses[billId];
    if (status == null) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '订单暂不可用',
      );
    }
    return ApiDataResult(
      success: true,
      code: 0,
      data: {
        'bill': {'id': billId, 'status': status},
      },
    );
  }

  @override
  Future<ApiDataResult> exchangeScoreForToken(
    String appToken,
    Map<String, dynamic> body,
  ) async {
    exchangeCalls++;
    lastExchangeBody = body;
    if (exchangeFailure) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '兑换被拒绝',
      );
    }
    return ApiDataResult(
      success: true,
      code: 0,
      data: {'sn': exchangeSn},
    );
  }
}

class FakeWalletAccountService extends AccountService {
  FakeWalletAccountService(this.account, {this.epoch = 0});

  Account? account;
  int epoch;

  @override
  Account? get current => account;

  @override
  int get sessionEpoch => epoch;

  @override
  Future<void> initialize() async {}
}

class FakeAlipayService extends AlipayService {
  FakeAlipayService([
    this.outcome = const AlipayOutcome(
      AlipayResultKind.processing,
      '支付结果确认中',
    ),
  ]);

  AlipayOutcome outcome;
  int calls = 0;
  String? lastOrderInfo;

  @override
  Future<AlipayOutcome> pay(String orderInfo) async {
    calls++;
    lastOrderInfo = orderInfo;
    return outcome;
  }
}

Account walletAccount({
  String id = 'account-1',
  String token = 'main-token',
  String appToken = 'app-token',
}) {
  return Account(
    id: id,
    token: token,
    appToken: appToken,
    phone: '13800000000',
    name: '测试账号',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

Map<String, dynamic> walletData({
  String endpointId = 'ep-1',
  String ownerId = 'owner-1',
  double balance = 8.5,
}) {
  return {
    'aw': {
      'ep': {'id': endpointId, 'name': '主钱包'},
      'owner': {'id': ownerId},
      'total': balance,
    },
    'eps': const [],
  };
}

Map<String, dynamic> walletProduct({
  String id = 'p1',
  String name = '充值 10 元',
  double price = 9.9,
  double? originalPrice = 10.0,
}) {
  return {
    'id': id,
    'name': name,
    'curPrice': price,
    'ogiPrice': originalPrice,
    'desc': '',
  };
}
