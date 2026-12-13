import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/models/wallet.dart';
import '../../core/models/water_usage.dart';
import '../../core/services/account_service.dart';
import '../../core/services/alipay_service.dart';
import '../../core/services/drink_api_service.dart';

/// 驱动钱包与充值页：钱包/产品/积分查询、一次性充值、支付宝与兑换核对。
class WalletController extends GetxController {
  WalletController({
    DrinkApiService? apiService,
    AccountService? accountService,
    AlipayService? alipayService,
  }) : _api = apiService ?? DrinkApiService(),
       _accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : null),
       _alipay = alipayService ?? AlipayService();

  final DrinkApiService _api;
  final AccountService? _accountService;
  final AlipayService _alipay;

  final RxBool isLoading = false.obs;
  final RxBool missingAppToken = false.obs;
  final RxnString walletError = RxnString();
  final RxList<WalletAccount> wallets = <WalletAccount>[].obs;
  final RxnString selectedWalletKey = RxnString();

  final RxBool productsLoading = false.obs;
  final RxnString productsError = RxnString();
  final RxList<RechargeProduct> products = <RechargeProduct>[].obs;
  final RxnString selectedProductId = RxnString();

  final RxnInt availableScore = RxnInt();
  final RxBool scoreLoading = false.obs;
  final RxnString scoreError = RxnString();

  final RxBool rechargeInProgress = false.obs;
  final RxnString pendingOrderId = RxnString();
  final RxBool queryingOrder = false.obs;
  final RxString message = ''.obs;

  final RxBool exchangeInProgress = false.obs;

  int _generation = 0;

  /// 产生待确认订单时使用的应用 Token；账号变化后不再展示旧订单。
  String? _pendingToken;

  Account? get account => _accountService?.current;

  String get appToken => account?.appToken ?? '';

  WalletAccount? get selectedWallet {
    final key = selectedWalletKey.value;
    if (key == null) return null;
    for (final wallet in wallets) {
      if (wallet.identity == key) return wallet;
    }
    return null;
  }

  RechargeProduct? get selectedProduct {
    final id = selectedProductId.value;
    if (id == null) return null;
    for (final product in products) {
      if (product.id == id) return product;
    }
    return null;
  }

  bool get busy => rechargeInProgress.value || exchangeInProgress.value;

  int get _epoch => _accountService?.sessionEpoch ?? 0;

  bool _current(int generation, int epoch) =>
      generation == _generation &&
      (_accountService == null || _accountService.sessionEpoch == epoch);

  /// 首次加载或重试。
  Future<void> load() async {
    if (isLoading.value || busy || queryingOrder.value) return;
    await _accountService?.initialize();
    final epoch = _epoch;
    final generation = ++_generation;
    isLoading.value = true;
    walletError.value = null;
    productsError.value = null;
    productsLoading.value = false;
    scoreError.value = null;
    message.value = '';
    if (appToken.isEmpty || appToken != _pendingToken) {
      pendingOrderId.value = null;
      _pendingToken = null;
    }
    availableScore.value = null;
    wallets.clear();
    products.clear();
    selectedWalletKey.value = null;
    selectedProductId.value = null;

    try {
      final current = account;
      if (current == null || current.appToken.isEmpty) {
        missingAppToken.value = true;
        isLoading.value = false;
        return;
      }
      missingAppToken.value = false;
      await _loadBalances(
        generation,
        epoch,
        initial: true,
        loadProducts: true,
      );
    } finally {
      if (generation == _generation) isLoading.value = false;
    }
  }

  Future<void> refreshData() async {
    if (isLoading.value) return;
    await load();
  }

  Future<void> _loadBalances(
    int generation,
    int epoch, {
    bool initial = false,
    bool loadProducts = false,
  }) async {
    final token = appToken;
    if (token.isEmpty) return;
    if (initial) scoreLoading.value = true;
    final walletFuture = _api.walletOwnerForToken(token);
    final scoreFuture = _api.appScoreForToken(token);
    final walletResult = await walletFuture;
    final scoreResult = await scoreFuture;
    if (!_current(generation, epoch)) return;

    var walletChanged = false;
    if (walletResult.isSessionExpired) {
      missingAppToken.value = true;
      walletError.value = '登录已失效，请重新检测账号';
    } else if (!walletResult.success) {
      walletError.value = walletResult.message ?? '钱包加载失败，请重试';
    } else {
      try {
        final parsed = parseWallets(_body(walletResult));
        if (parsed == null) {
          walletError.value = '钱包加载失败，请重试';
        } else {
          final previous = selectedWalletKey.value;
          wallets.assignAll(parsed);
          walletError.value = null;
          if (parsed.isEmpty) {
            walletChanged = previous != null;
            selectedWalletKey.value = null;
          } else if (previous != null &&
              parsed.any((wallet) => wallet.identity == previous)) {
            selectedWalletKey.value = previous;
          } else {
            walletChanged = true;
            selectedWalletKey.value = parsed.first.identity;
          }
          if (walletChanged) {
            // 选中的钱包已变化：旧产品与旧选择不能再用于新钱包下单。
            products.clear();
            selectedProductId.value = null;
            productsError.value = null;
          }
        }
      } on FormatException catch (exception) {
        walletError.value = exception.message;
      }
    }

    scoreLoading.value = false;
    if (scoreResult.isSessionExpired) {
      availableScore.value = null;
      scoreError.value = '登录已失效，请重新检测账号';
    } else if (!scoreResult.success) {
      availableScore.value = null;
      scoreError.value = scoreResult.message ?? '可用积分加载失败';
    } else {
      try {
        availableScore.value = parseAvailableScore(_body(scoreResult));
        scoreError.value = null;
      } on FormatException catch (exception) {
        availableScore.value = null;
        scoreError.value = exception.message;
      }
    }

    final wallet = selectedWallet;
    if (wallet != null && (loadProducts || walletChanged)) {
      await _loadProducts(generation, epoch, wallet.endpointId);
    }
  }

  Future<void> _loadProducts(
    int generation,
    int epoch,
    String endpointId,
  ) async {
    final walletKey = selectedWalletKey.value;
    productsLoading.value = true;
    productsError.value = null;
    products.clear();
    selectedProductId.value = null;
    final result = await _api.rechargeProductsForToken(
      appToken,
      endpointId,
    );
    if (!_current(generation, epoch) ||
        selectedWalletKey.value != walletKey) {
      return;
    }
    if (result.isSessionExpired) {
      productsError.value = '登录已失效，请重新检测账号';
    } else if (!result.success) {
      productsError.value = result.message ?? '充值产品加载失败，请重试';
    } else {
      try {
        final parsed = parseRechargeProducts(_body(result));
        if (parsed == null) {
          productsError.value = '充值产品加载失败，请重试';
        } else {
          products.assignAll(parsed);
        }
      } on FormatException catch (exception) {
        productsError.value = exception.message;
      }
    }
    productsLoading.value = false;
  }

  /// 切换目标钱包并加载其充值产品。
  Future<void> selectWallet(String walletKey) async {
    if (busy || selectedWalletKey.value == walletKey) return;
    selectedWalletKey.value = walletKey;
    selectedProductId.value = null;
    final generation = _generation;
    final epoch = _epoch;
    final wallet = selectedWallet;
    if (wallet == null) return;
    await _loadProducts(generation, epoch, wallet.endpointId);
  }

  void selectProduct(String productId) {
    if (busy) return;
    selectedProductId.value = productId;
  }

  /// 重新加载充值产品。
  Future<void> retryProducts() async {
    if (busy) return;
    final wallet = selectedWallet;
    if (wallet == null) return;
    await _loadProducts(_generation, _epoch, wallet.endpointId);
  }

  /// 重新加载钱包与积分。
  Future<void> retryBalances() async {
    if (busy || queryingOrder.value) return;
    final generation = _generation;
    final epoch = _epoch;
    await _loadBalances(
      generation,
      epoch,
      initial: true,
      loadProducts: true,
    );
  }

  /// 一次性充值：创建订单 → 预支付 → 拉起支付宝。重复调用会被挡住。
  Future<void> recharge() async {
    if (busy) return;
    if (pendingOrderId.value != null) {
      message.value = '已有待确认充值订单，请先查询结果；如已付款请勿重复充值';
      return;
    }
    final wallet = selectedWallet;
    final product = selectedProduct;
    final token = appToken;
    if (wallet == null || product == null || token.isEmpty) {
      message.value = '请先选择钱包与充值产品';
      return;
    }
    final generation = _generation;
    final epoch = _epoch;
    rechargeInProgress.value = true;
    message.value = '正在创建充值订单…';
    try {
      final orderResult = await _api.createRechargeOrderForToken(
        token,
        rechargeOrderBody(
          endpointId: wallet.endpointId,
          ownerId: wallet.ownerId,
          productId: product.id,
        ),
      );
      if (!_current(generation, epoch)) return;
      if (!orderResult.success) {
        message.value = orderResult.isSessionExpired
            ? '登录已失效，请重新检测账号'
            : (orderResult.message ?? '充值订单创建失败，请重试');
        rechargeInProgress.value = false;
        return;
      }
      final orderId = parseRechargeOrderId(_body(orderResult));
      if (orderId == null) {
        message.value = '创建订单响应缺少订单号，请核对后再试';
        rechargeInProgress.value = false;
        return;
      }
      pendingOrderId.value = orderId;
      _pendingToken = token;
      message.value = '订单已创建，正在拉起支付宝…';

      final prepayResult = await _api.prepayAlipayForToken(token, orderId);
      if (!_current(generation, epoch)) return;
      if (!prepayResult.success) {
        message.value = prepayResult.isSessionExpired
            ? '登录已失效，请重新检测账号'
            : '支付参数获取失败；如已完成付款，请查询本次充值结果';
        rechargeInProgress.value = false;
        return;
      }
      final paymentString = parseAlipayPaymentString(_body(prepayResult));
      if (paymentString == null) {
        message.value = '支付参数为空；如已完成付款，请查询本次充值结果';
        rechargeInProgress.value = false;
        return;
      }

      final outcome = await _alipay.pay(paymentString);
      if (!_current(generation, epoch)) return;
      switch (outcome.kind) {
        case AlipayResultKind.success:
          message.value = '支付成功，正在确认订单…';
          rechargeInProgress.value = false;
          await queryPendingOrder();
          return;
        case AlipayResultKind.processing:
          message.value = '支付结果确认中，请稍后刷新余额';
          break;
        case AlipayResultKind.cancelled:
          message.value = '已取消支付；如已完成付款，请查询本次充值结果';
          break;
        case AlipayResultKind.failed:
          message.value = '${outcome.message}；如已完成付款，请查询本次充值结果';
          break;
      }
      rechargeInProgress.value = false;
    } catch (error) {
      if (_current(generation, epoch)) {
        message.value = '充值请求异常：$error；如已完成付款，请查询本次充值结果';
      }
    } finally {
      // 账号切换或刷新会让本次结果失效，但忙碌标志属于控制器本身，必须复位。
      rechargeInProgress.value = false;
    }
  }

  /// 查询待确认的充值订单；只查询，不自动重试支付或创建订单。
  Future<void> queryPendingOrder() async {
    final orderId = pendingOrderId.value;
    final token = appToken;
    if (orderId == null || token.isEmpty || queryingOrder.value) return;
    final generation = _generation;
    final epoch = _epoch;
    queryingOrder.value = true;
    try {
      final result = await _api.billDetailForToken(token, orderId);
      if (!_current(generation, epoch)) return;
      if (!result.success) {
        message.value = result.isSessionExpired
            ? '登录已失效，请重新检测账号'
            : '尚未确认付款；如已付款，请勿重复充值';
        return;
      }
      final int status;
      try {
        status = parseRechargeBillStatus(
          _body(result),
          orderId: orderId,
        );
      } on FormatException catch (exception) {
        message.value = '${exception.message}；如已付款，请勿重复充值';
        return;
      }
      switch (status) {
        case 3:
          pendingOrderId.value = null;
          _pendingToken = null;
          message.value = '充值订单已付款';
          await _loadBalances(generation, epoch);
          break;
        case 4:
          pendingOrderId.value = null;
          _pendingToken = null;
          message.value = '充值付款失败，请重新发起充值';
          break;
        case 9:
          pendingOrderId.value = null;
          _pendingToken = null;
          message.value = '充值订单已取消';
          break;
        default:
          message.value = '尚未确认付款；如已付款，请勿重复充值';
      }
    } catch (error) {
      if (_current(generation, epoch)) {
        message.value = '订单查询异常：$error；如已付款，请勿重复充值';
      }
    } finally {
      queryingOrder.value = false;
    }
  }

  /// 积分兑换：固定档位 × 份数，只提交一次；结果由账单状态核对。
  Future<void> exchange({
    required int unitScore,
    required int quantity,
  }) async {
    if (busy) return;
    final wallet = selectedWallet;
    final token = appToken;
    final available = availableScore.value;
    if (wallet == null || token.isEmpty) {
      message.value = '请先选择目标钱包';
      return;
    }
    if (available == null) {
      message.value = '可用积分加载失败，不能提交兑换';
      return;
    }
    final total = exchangeTotalScore(
      unitScore: unitScore,
      quantity: quantity,
      available: available,
    );
    if (total == null) {
      message.value = '份数无效或积分不足，请重新选择';
      return;
    }

    final generation = _generation;
    final epoch = _epoch;
    exchangeInProgress.value = true;
    message.value = '正在兑换并更新余额，请稍候…';
    try {
      final result = await _api.exchangeScoreForToken(
        token,
        exchangeRequestBody(endpointId: wallet.endpointId, score: total),
      );
      if (!_current(generation, epoch)) return;
      if (!result.success) {
        message.value = result.isSessionExpired
            ? '登录已失效，请重新检测账号'
            : (result.message ?? '兑换失败，请核对后重试');
        return;
      }

      final billId = parseExchangeBillId(_body(result));
      var completed = false;
      if (billId != null) {
        final billResult = await _api.billDetailForToken(token, billId);
        if (!_current(generation, epoch)) return;
        completed = billResult.success &&
            isExchangeCompleted(_body(billResult), billId);
      }
      message.value = completed
          ? '兑换已完成，${formatUsageYuan(total)} 已兑换至「${wallet.name}」'
          : '兑换结果待确认，请先核对官方记录，勿重复兑换';

      // 无论核对结果如何都刷新余额；不自动重试兑换。
      await _loadBalances(generation, epoch);
    } catch (error) {
      if (_current(generation, epoch)) {
        message.value = '兑换请求异常：$error；请先核对官方记录，勿重复兑换';
      }
    } finally {
      exchangeInProgress.value = false;
    }
  }

  Map<String, dynamic>? _body(ApiDataResult result) {
    if (result.code == null) return null;
    return <String, dynamic>{
      'code': result.code,
      'msg': result.message,
      'data': result.data,
    };
  }
}
