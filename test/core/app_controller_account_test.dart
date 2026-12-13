import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/app_controller.dart';
import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/account_balance.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/features/home/home_controller.dart';

class _FakeApi extends DrinkApiService {
  _FakeApi() : super.test();

  final List<TokenProbeResult> probeResults = [];

  @override
  Future<TokenProbeResult> probeToken(String token) async {
    if (probeResults.isEmpty) {
      return const TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: 'unexpected probe',
      );
    }
    return probeResults.removeAt(0);
  }

  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<List<Map<String, dynamic>>> getDeviceList() async => [];

  @override
  Future<AccountBalance?> accountBalance({
    String? mainToken,
    String? appToken,
  }) async => null;
}

Account _account(String id, String token) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: 'uid-$id',
    eid: 'eid-$id',
    phone: '1380000000$id',
    name: 'Account $id',
    token: token,
    status: AccountStatus.active,
    createdAt: time,
    updatedAt: time,
  );
}

Future<AccountStore> _storeWith(List<Account> accounts, String currentId) async {
  final store = AccountStore();
  await store.load();
  await store.replaceAll(accounts, currentId: currentId);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  test('startup restores the current account from the store', () async {
    await _storeWith([_account('a1', 'token-a')], 'a1');

    // A fresh store proves startup reads persisted state, not a live object.
    final api = _FakeApi();
    final service = AccountService(store: AccountStore(), apiService: api);
    final controller = AppController(accountService: service);

    expect(await controller.checkAndGetLoginStatus(), isTrue);
    expect(controller.isLoggedIn.value, isTrue);
    expect(service.current!.id, 'a1');
    expect(api.activeToken, 'token-a');
  });

  test('startup reads a migrated legacy token as the current account', () async {
    SharedPreferences.setMockInitialValues({
      AccountStore.legacyTokenKey: jsonEncode({
        'uid': 'legacy-uid',
        'eid': 'legacy-eid',
        'token': 'legacy-token',
      }),
      AccountStore.legacyLoginKey: true,
    });
    final api = _FakeApi();
    final service = AccountService(store: AccountStore(), apiService: api);
    final controller = AppController(accountService: service);

    expect(await controller.checkAndGetLoginStatus(), isTrue);
    expect(service.accounts, hasLength(1));
    expect(service.current!.token, 'legacy-token');
    expect(api.activeToken, 'legacy-token');
  });

  test('switching accounts deletes HomeController and opens a fresh HomePage',
      () async {
    final store = await _storeWith(
      [_account('a1', 'token-a'), _account('b1', 'token-b')],
      'a1',
    );
    final api = _FakeApi();
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    var homeOpened = 0;
    final controller = AppController(
      accountService: service,
      onOpenHome: () => homeOpened++,
    );
    Get.put<AccountService>(service);
    Get.put(HomeController(apiService: api));

    expect(await controller.switchAccount('b1'), isTrue);

    expect(service.currentAccountId, 'b1');
    expect(api.activeToken, 'token-b');
    expect(Get.isRegistered<HomeController>(), isFalse);
    expect(homeOpened, 1);
  });

  test('logout clears the session and returns to login', () async {
    final store = await _storeWith([_account('a1', 'token-a')], 'a1');
    final api = _FakeApi();
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    var loginOpened = 0;
    final controller = AppController(
      accountService: service,
      onOpenLogin: () => loginOpened++,
    );
    Get.put(HomeController(apiService: api));

    await controller.logout();

    expect(service.current, isNull);
    expect(api.activeToken, isEmpty);
    expect(controller.isLoggedIn.value, isFalse);
    expect(loginOpened, 1);
    expect(
      Get.isRegistered<HomeController>(),
      isFalse,
      reason: 'logout 后重新登录不能复用旧账号的首页控制器',
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AccountStore.legacyLoginKey), isFalse);
    expect(prefs.getString(AccountStore.legacyTokenKey), isNull);
  });
}
