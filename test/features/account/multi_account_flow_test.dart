import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/app_controller.dart';
import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/account_balance.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/utils/account_prefs_keys.dart';
import 'package:drink_water_app/features/account/account_controller.dart';
import 'package:drink_water_app/features/home/home_controller.dart';

import '../home/fake_home_api_service.dart';

const _devices = [
  {'id': '101', 'name': '1栋101'},
  {'id': '102', 'name': '1栋102'},
];

Account _account({
  required String id,
  required String uid,
  required String token,
  String name = '',
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: uid,
    eid: 'eid-$id',
    phone: '1380000000$id',
    name: name.isEmpty ? 'Account $id' : name,
    token: token,
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

Future<AccountStore> _seededStore(List<Account> accounts, String? currentId) async {
  final store = AccountStore();
  await store.load();
  if (accounts.isNotEmpty) {
    await store.replaceAll(accounts, currentId: currentId);
  }
  return store;
}

class _FlowApi extends FakeHomeApiService {
  _FlowApi({this.probes = const {}}) : super(devices: _devices);

  final Map<String, TokenProbeResult> probes;

  @override
  Future<TokenProbeResult> probeToken(String token) async {
    return probes[token] ??
        const TokenProbeResult.failure(
          TokenProbeFailure.rejected,
          message: 'Token 无效或已过期',
        );
  }

  @override
  Future<AccountBalance?> accountBalance({
    String? mainToken,
    String? appToken,
  }) async {
    return activeToken == 'token-a'
        ? const AccountBalance(walletYuan: 10, score: 100)
        : const AccountBalance(walletYuan: 20, score: 200);
  }
}

/// 模拟服务端 -99。
class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.body);

  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  test('migration keeps the legacy account and its device preferences', () async {
    SharedPreferences.setMockInitialValues({
      AccountStore.legacyTokenKey:
          '{"uid":"u-legacy","eid":"e-legacy","token":"legacy-token"}',
      AccountStore.legacyLoginKey: true,
      'default_device_id': '101',
      'last_selected_device_id': '102',
      'device_order': ['102', '101'],
      'device_list_layout': 'grid',
      'device_note_101': '茶水间',
    });

    final store = AccountStore();
    await store.load();
    final migrated = store.currentAccount;
    expect(migrated, isNotNull);
    expect(migrated!.token, 'legacy-token');
    expect(migrated.uid, 'u-legacy');
    expect(store.accounts, hasLength(1), reason: '二次加载不得重复建号');

    final keys = AccountPrefsKeys(migrated.id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(keys.key('default_device_id')), '101');
    expect(prefs.getStringList(keys.key('device_order')), ['102', '101']);
    expect(prefs.getString(keys.note('101')), '茶水间');

    final service = AccountService(store: store, apiService: _FlowApi());
    await service.initialize();
    final controller = HomeController(
      apiService: _FlowApi(),
      accountService: service,
    );
    await controller.loadDevices();

    expect(controller.defaultDeviceId.value, '101');
    expect(controller.layoutMode.value, 'grid');
    expect(controller.deviceList.first.id, '102', reason: '迁移的排序仍生效');
    expect(
      controller.deviceList.firstWhere((d) => d.id == '101').note,
      '茶水间',
    );
    expect(
      controller.deviceList[controller.selectedDeviceIndex.value].id,
      '101',
      reason: '显式默认优先于最近选择',
    );
  });

  test('a batch import merges duplicates by uid and keeps the current account', () async {
    final existing = _account(id: 'a1', uid: 'u1', token: 'old-token');
    final other = _account(id: 'a2', uid: 'u2', token: 'token-b');
    final store = await _seededStore([existing, other], 'a2');
    final api = _FlowApi(
      probes: {
        'new-token': const TokenProbeResult.valid(
          uid: 'u1',
          phone: '1380000000a1',
          name: 'Renamed',
        ),
        'third-token': const TokenProbeResult.valid(uid: 'u3'),
      },
    );
    final service = AccountService(store: store, apiService: api);
    await service.initialize();

    final outcome = await service.importInput(
      'new-token\nthird-token\nnew-token',
    );

    expect(outcome.savedCount, greaterThan(0));
    expect(service.accounts, hasLength(3), reason: '同 uid 合并，不重复建号');
    final merged = service.accounts.firstWhere((a) => a.uid == 'u1');
    expect(merged.id, 'a1');
    expect(merged.token, 'new-token');
    expect(merged.name, 'Renamed');
    expect(
      service.accounts.where((a) => a.uid == 'u1'),
      hasLength(1),
      reason: '末行的重复 Token 不得再建一个号',
    );
    expect(service.currentAccountId, 'a2');
  });

  test('switching accounts isolates device preferences and balances', () async {
    final a = _account(id: 'a1', uid: 'u1', token: 'token-a');
    final b = _account(id: 'a2', uid: 'u2', token: 'token-b');
    final store = await _seededStore([a, b], 'a1');
    final api = _FlowApi();
    final service = AccountService(store: store, apiService: api);
    await service.initialize();

    var controller = HomeController(apiService: api, accountService: service);
    await controller.loadDevices();
    await pumpEventQueue();
    expect(controller.walletBalance.value, 10);
    await controller.setDefaultDevice(
      controller.deviceList.firstWhere((d) => d.id == '101'),
    );

    await service.switchTo('a2');
    controller = HomeController(apiService: api, accountService: service);
    await controller.loadDevices();
    await pumpEventQueue();
    expect(controller.defaultDeviceId.value, isNull, reason: 'B 没有默认设备');
    expect(controller.walletBalance.value, 20, reason: 'B 的余额按 B 的 Token 取');
    await controller.setDefaultDevice(
      controller.deviceList.firstWhere((d) => d.id == '102'),
    );

    await service.switchTo('a1');
    controller = HomeController(apiService: api, accountService: service);
    await controller.loadDevices();
    await pumpEventQueue();
    expect(controller.defaultDeviceId.value, '101');
    expect(controller.walletBalance.value, 10);

    final keysA = AccountPrefsKeys('a1');
    final keysB = AccountPrefsKeys('a2');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(keysA.key('default_device_id')), '101');
    expect(prefs.getString(keysB.key('default_device_id')), '102');
  });

  test('-99 keeps the account and only marks it expired', () async {
    final only = _account(id: 'a1', uid: 'u1', token: 'token-a');
    final store = await _seededStore([only], 'a1');
    final api = DrinkApiService();
    api.setHttpClientAdapter(_JsonAdapter('{"code":-99,"msg":"expired"}'));
    final service = AccountService(store: store, apiService: api);
    await service.initialize();

    final devices = await api.getDeviceList();
    await pumpEventQueue();

    expect(devices.single['id'], 'error');
    expect(service.accounts, hasLength(1), reason: '失效不得删号');
    expect(service.currentAccountId, 'a1');
    expect(service.current!.status, AccountStatus.expired);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AccountStore.storeKey);
    expect(raw, contains('token-a'), reason: '存储里仍保留可管理的账号');
    expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
  });

  test('deleting the last account clears the session and opens login', () async {
    final only = _account(id: 'a1', uid: 'u1', token: 'token-a');
    final store = await _seededStore([only], 'a1');
    final api = _FlowApi();
    final service = AccountService(store: store, apiService: api);
    await service.initialize();

    var loginOpened = 0;
    final app = AppController(
      accountService: service,
      onOpenHome: () {},
      onOpenLogin: () => loginOpened++,
    );
    final accountController = AccountController(
      accountService: service,
      appController: app,
    );
    await accountController.reloadAccounts();

    await accountController.remove('a1');

    expect(loginOpened, 1);
    expect(service.current, isNull);
    expect(service.accounts, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AccountStore.legacyLoginKey), isFalse);
    expect(prefs.getString(AccountStore.legacyTokenKey), isNull);
  });
}
