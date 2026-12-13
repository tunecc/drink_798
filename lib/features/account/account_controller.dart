import 'dart:async';

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/app_controller.dart';
import '../../core/models/account.dart';
import '../../core/models/account_balance.dart';
import '../../core/services/account_service.dart';
import '../../core/services/drink_api_service.dart';

/// 单个账号卡片的余额快照。
///
/// [tokenSignature] 用于确认异步返回时账号 Token 未被替换；[balance] 为空
/// 表示接口失败或该账号没有任何可展示数值，界面显示 `--`。
class AccountBalanceSnapshot {
  const AccountBalanceSnapshot({
    required this.tokenSignature,
    this.balance,
    this.loading = false,
  });

  final String tokenSignature;
  final AccountBalance? balance;
  final bool loading;

  double? get walletYuan => balance?.walletYuan;
  int? get score => balance?.score;
}

/// Drives the account management page.
class AccountController extends GetxController {
  AccountController({
    AccountService? accountService,
    AppController? appController,
    DrinkApiService? apiService,
  }) : _service =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : AccountService()) {
    _app =
        appController ??
        (Get.isRegistered<AppController>()
            ? Get.find<AppController>()
            : AppController(accountService: _service));
    _api = apiService ?? _service.apiService;
  }

  final AccountService _service;
  late final AppController _app;
  late final DrinkApiService _api;

  static const int _balanceConcurrency = 3;

  final RxList<Account> accounts = <Account>[].obs;
  final Rxn<AccountImportOutcome> lastImport =
      Rxn<AccountImportOutcome>();
  final RxString lastRecheckMessage = ''.obs;
  final RxMap<String, AccountBalanceSnapshot> balances =
      <String, AccountBalanceSnapshot>{}.obs;
  final Set<String> _balanceRequests = <String>{};

  String? get currentAccountId => _service.currentAccountId;

  @override
  void onInit() {
    super.onInit();
    reloadAccounts();
  }

  Future<void> reloadAccounts() async {
    await _service.initialize();
    accounts.assignAll(_service.accounts);
    final ids = accounts.map((account) => account.id).toSet();
    balances.removeWhere((id, _) => !ids.contains(id));
    // 余额失败不能拖慢重检、导入等主流程；卡片先进入加载态，完成后自行刷新。
    unawaited(refreshBalances());
  }

  /// 刷新全部账号的钱包余额与积分。
  ///
  /// 每批最多同时请求 3 个账号，账号多时也不会一次打满连接。已展示的数值
  /// 在刷新期间保留，避免卡片闪烁。
  Future<void> refreshBalances() async {
    final snapshot = accounts.toList();
    for (final account in snapshot) {
      final signature = _tokenSignature(account);
      final existing = balances[account.id];
      if (existing == null || existing.tokenSignature != signature) {
        balances[account.id] = AccountBalanceSnapshot(
          tokenSignature: signature,
          loading: true,
        );
      }
    }
    for (var i = 0; i < snapshot.length; i += _balanceConcurrency) {
      final chunk = snapshot.skip(i).take(_balanceConcurrency);
      await Future.wait(chunk.map(_loadBalance));
    }
  }

  Future<void> refreshBalance(String id) async {
    final account = _findAccount(id);
    if (account == null) return;
    final signature = _tokenSignature(account);
    final existing = balances[id];
    if (existing == null || existing.tokenSignature != signature) {
      balances[id] = AccountBalanceSnapshot(
        tokenSignature: signature,
        loading: true,
      );
    }
    await _loadBalance(account);
  }

  Future<void> _loadBalance(Account account) async {
    final signature = _tokenSignature(account);
    final requestKey = '${account.id}|$signature';
    if (!_balanceRequests.add(requestKey)) return;
    try {
      final balance = await _api.accountBalance(
        mainToken: account.token,
        appToken: account.appToken,
      );
      if (!_matchesCurrent(account.id, signature)) return;
      balances[account.id] = AccountBalanceSnapshot(
        tokenSignature: signature,
        balance: balance,
      );
    } catch (_) {
      if (!_matchesCurrent(account.id, signature)) return;
      balances[account.id] = AccountBalanceSnapshot(
        tokenSignature: signature,
      );
    } finally {
      _balanceRequests.remove(requestKey);
    }
  }

  Account? _findAccount(String id) {
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  String _tokenSignature(Account account) =>
      '${account.token}\u0000${account.appToken}';

  bool _matchesCurrent(String id, String signature) {
    final account = _findAccount(id);
    return account != null && _tokenSignature(account) == signature;
  }

  Future<void> importTokens(String raw) async {
    lastImport.value = await _service.importInput(raw);
    await reloadAccounts();
  }

  Future<void> select(String id) async {
    await _app.switchAccount(id);
  }

  Future<void> recheck(String id) async {
    final result = await _service.recheck(id);
    lastRecheckMessage.value = result.message;
    await reloadAccounts();
  }

  Future<void> rename(String id, String name) async {
    await _service.rename(id, name);
    await reloadAccounts();
  }

  Future<void> remove(String id) async {
    final wasCurrent = _service.currentAccountId == id;
    final wasLast = _service.accounts.length == 1;

    if (!await _service.delete(id)) return;
    await reloadAccounts();

    if (wasLast) {
      await _app.logout();
      return;
    }
    if (wasCurrent && _service.current != null) {
      await _app.switchAccount(_service.current!.id);
    }
  }

  void copyToken(Account account) {
    final hasMain = account.token.trim().isNotEmpty;
    final token = hasMain ? account.token : account.appToken;
    if (token.trim().isEmpty) {
      Get.snackbar(
        '提示',
        '该账号还没有可复制的 Token',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 2),
      );
      return;
    }
    Clipboard.setData(ClipboardData(text: token));
    Get.snackbar(
      '已复制',
      '${hasMain ? '主 Token' : '设备 Token'}已复制到剪贴板',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }
}
