import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/app_controller.dart';
import '../../core/models/account.dart';
import '../../core/services/account_service.dart';

/// Drives the account management page.
class AccountController extends GetxController {
  AccountController({
    AccountService? accountService,
    AppController? appController,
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
  }

  final AccountService _service;
  late final AppController _app;

  final RxList<Account> accounts = <Account>[].obs;
  final Rxn<AccountImportOutcome> lastImport =
      Rxn<AccountImportOutcome>();
  final RxString lastRecheckMessage = ''.obs;

  String? get currentAccountId => _service.currentAccountId;

  @override
  void onInit() {
    super.onInit();
    reloadAccounts();
  }

  Future<void> reloadAccounts() async {
    await _service.initialize();
    accounts.assignAll(_service.accounts);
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
