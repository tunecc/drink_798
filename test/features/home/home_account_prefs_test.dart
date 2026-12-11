import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/features/home/home_controller.dart';

import 'fake_home_api_service.dart';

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

Future<AccountService> _serviceWithCurrent(String currentId) async {
  final store = AccountStore();
  await store.load();
  await store.replaceAll(
    [_account('a1', 'token-a'), _account('b1', 'token-b')],
    currentId: currentId,
  );
  final service = AccountService(
    store: store,
    apiService: FakeHomeApiService(),
  );
  await service.initialize();
  return service;
}

FakeHomeApiService _api() => FakeHomeApiService(
  devices: const [
    {'id': 'dev-a', 'name': 'Device A'},
    {'id': 'dev-b', 'name': 'Device B'},
  ],
);

class _GatedHomeApi extends FakeHomeApiService {
  final Completer<List<Map<String, dynamic>>> gate = Completer();

  @override
  Future<List<Map<String, dynamic>>> getDeviceList() {
    deviceListCalls++;
    return gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  test('a controller with account A loads A preferences', () async {
    SharedPreferences.setMockInitialValues({
      'account:a1:default_device_id': 'dev-a',
      'account:a1:last_selected_device_id': 'dev-b',
      'account:a1:device_order': ['dev-b', 'dev-a'],
      'account:a1:device_note_dev-a': 'A note',
      'account:a1:device_list_layout': 'grid',
    });
    final service = await _serviceWithCurrent('a1');
    final controller = HomeController(
      apiService: _api(),
      accountService: service,
    );

    await controller.loadDevices();

    expect(controller.defaultDeviceId.value, 'dev-a');
    expect(controller.deviceList.first.id, 'dev-b', reason: 'saved order');
    expect(controller.deviceList.first.note, isNull,
        reason: 'note belongs to A on dev-a');
    expect(
      controller.deviceList.firstWhere((d) => d.id == 'dev-a').note,
      'A note',
    );
    expect(controller.layoutMode.value, 'grid');
    expect(
      controller.deviceList[controller.selectedDeviceIndex.value].id,
      'dev-a',
      reason: 'explicit default wins over last selection',
    );
  });

  test('a controller with account B does not see A preferences', () async {
    SharedPreferences.setMockInitialValues({
      'account:a1:default_device_id': 'dev-a',
      'account:a1:last_selected_device_id': 'dev-b',
      'account:a1:device_order': ['dev-b', 'dev-a'],
      'account:a1:device_note_dev-a': 'A note',
      'account:a1:device_list_layout': 'grid',
      'account:b1:default_device_id': 'dev-b',
      'account:b1:last_selected_device_id': 'dev-a',
      'account:b1:device_list_layout': 'list',
      'account:b1:device_note_dev-b': 'B note',
    });
    final service = await _serviceWithCurrent('b1');
    final controller = HomeController(
      apiService: _api(),
      accountService: service,
    );

    await controller.loadDevices();

    expect(controller.defaultDeviceId.value, 'dev-b');
    expect(controller.layoutMode.value, 'list');
    expect(
      controller.deviceList.firstWhere((d) => d.id == 'dev-b').note,
      'B note',
    );
    expect(
      controller.deviceList.firstWhere((d) => d.id == 'dev-a').note,
      isNull,
      reason: 'A note must not leak into B',
    );
    expect(
      controller.deviceList[controller.selectedDeviceIndex.value].id,
      'dev-b',
    );
  });

  test('without an account the legacy global keys still apply', () async {
    SharedPreferences.setMockInitialValues({
      'default_device_id': 'dev-a',
      'device_order': ['dev-b', 'dev-a'],
      'device_note_dev-a': 'legacy note',
      'device_list_layout': 'grid',
    });
    final controller = HomeController(apiService: _api());

    await controller.loadDevices();

    expect(controller.defaultDeviceId.value, 'dev-a');
    expect(controller.deviceList.first.id, 'dev-b');
    expect(
      controller.deviceList.firstWhere((d) => d.id == 'dev-a').note,
      'legacy note',
    );
    expect(controller.layoutMode.value, 'grid');
  });

  test('a device list started under account A does not update after switching '
      'to account B', () async {
    SharedPreferences.setMockInitialValues({});
    final service = await _serviceWithCurrent('a1');
    final api = _GatedHomeApi();
    final controller = HomeController(
      apiService: api,
      accountService: service,
    );

    final load = controller.loadDevices();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isLoading.value, isTrue);

    await service.switchTo('b1');
    api.gate.complete(const [
      {'id': 'late-a', 'name': 'Late A'},
    ]);
    await load;

    expect(controller.deviceList, isEmpty);
    expect(controller.isLoading.value, isFalse);
  });
}
