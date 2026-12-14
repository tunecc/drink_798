import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/app_controller.dart';
import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/account_balance.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/account/account_controller.dart';
import 'package:drink_water_app/features/account/account_page.dart';
import 'package:drink_water_app/features/shared/water_notice.dart';

class _FakeProbeApi extends DrinkApiService {
  _FakeProbeApi() : super.test();

  final Map<String, TokenProbeResult> results = {};

  @override
  Future<TokenProbeResult> probeToken(String token) async {
    return results[token] ??
        const TokenProbeResult.failure(
          TokenProbeFailure.rejected,
          message: 'Token 无效或已过期',
        );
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

Account _account({
  required String id,
  required String token,
  String appToken = '',
  String name = '',
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: 'uid-$id',
    eid: 'eid-$id',
    phone: '1380000000$id',
    name: name,
    token: token,
    appToken: appToken,
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

Future<AccountService> _serviceWith(
  List<Account> accounts,
  String? currentId, {
  _FakeProbeApi? api,
}) async {
  final store = AccountStore();
  await store.load();
  if (accounts.isNotEmpty) {
    await store.replaceAll(accounts, currentId: currentId);
  }
  final service = AccountService(store: store, apiService: api ?? _FakeProbeApi());
  await service.initialize();
  return service;
}

Future<AccountController> _pumpAccountPage(
  WidgetTester tester, {
  required AccountService service,
}) async {
  final app = AppController(
    accountService: service,
    onOpenHome: () {},
    onOpenLogin: () {},
  );
  final controller = Get.put(
    AccountController(accountService: service, appController: app),
  );
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.lightTheme,
      home: const MediaQuery(
        data: MediaQueryData(size: Size(400, 900)),
        child: AccountPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  testWidgets('lists accounts with the current marker and status', (
    tester,
  ) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
      _account(
        id: 'b1',
        token: 'token-b',
        name: 'Bob',
        status: AccountStatus.expired,
      ),
    ], 'a1');
    await _pumpAccountPage(tester, service: service);

    expect(find.byKey(accountPageKey), findsOneWidget);
    expect(find.byKey(accountTileKey('a1')), findsOneWidget);
    expect(find.byKey(accountTileKey('b1')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(accountTileKey('a1')),
        matching: find.text('当前'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(accountTileKey('b1')),
        matching: find.text('当前'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(accountTileKey('b1')),
        matching: find.text('已过期'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows masked tokens and copies the full token', (tester) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'abcdefghijkl', name: 'Alice'),
    ], 'a1');
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await _pumpAccountPage(tester, service: service);

    expect(find.text('主 Token：abcd****ijkl'), findsOneWidget);
    expect(find.text('设备 Token：未添加'), findsOneWidget);
    expect(find.text('abcdefghijkl'), findsNothing);

    await tester.tap(find.byKey(accountCopyKey('a1')));
    await tester.pumpAndSettle();

    expect(copied, 'abcdefghijkl');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('a notice floats below the header with 16px side margins', (
    tester,
  ) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'abcdefghijkl', name: 'Alice'),
    ], 'a1');
    await _pumpAccountPage(tester, service: service);

    await tester.tap(find.byKey(accountCopyKey('a1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('主 Token已复制到剪贴板'), findsOneWidget);
    final notice = tester.getRect(find.byKey(waterNoticeKey));
    expect(notice.top, closeTo(WaterNotice.topOffset, 1));
    final page = tester.getRect(find.byType(GetMaterialApp));
    expect(notice.left, greaterThanOrEqualTo(WaterNotice.sideMargin));
    expect(
      notice.right,
      lessThanOrEqualTo(page.right - WaterNotice.sideMargin),
    );
    // 账号管理有自己的顶栏：通知整个落在顶栏下方，不压返回键和标题。
    final header = tester.getRect(find.byKey(accountBackKey));
    expect(
      header.bottom,
      lessThanOrEqualTo(notice.top),
      reason: '通知压住了顶栏：顶栏到 ${header.bottom}，通知从 ${notice.top} 开始',
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('shows main and device token states on the account card', (
    tester,
  ) async {
    final service = await _serviceWith([
      _account(
        id: 'a1',
        token: 'main-token-1234',
        appToken: 'app-token-5678',
        name: 'Alice',
      ),
    ], 'a1');

    await _pumpAccountPage(tester, service: service);

    expect(find.text('主 Token：main****1234'), findsOneWidget);
    expect(find.text('设备 Token：app-****5678'), findsOneWidget);
  });

  testWidgets('renames an account', (tester) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
    ], 'a1');
    await _pumpAccountPage(tester, service: service);

    await tester.tap(find.byKey(accountRenameKey('a1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(accountRenameFieldKey), 'Alicia');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(service.accounts.single.name, 'Alicia');
    expect(find.text('Alicia'), findsOneWidget);
  });

  testWidgets('rechecks and reflects active/expired transitions', (
    tester,
  ) async {
    final api = _FakeProbeApi();
    final service = await _serviceWith([
      _account(
        id: 'a1',
        token: 'token-a',
        name: 'Alice',
        status: AccountStatus.expired,
      ),
    ], 'a1', api: api);
    api.results['token-a'] = const TokenProbeResult.valid(
      uid: 'uid-a1',
      phone: '13800000001',
      name: 'Alice Again',
    );
    await _pumpAccountPage(tester, service: service);

    await tester.tap(find.byKey(accountRecheckKey('a1')));
    await tester.pumpAndSettle();

    expect(find.text('有效'), findsOneWidget);
    expect(find.text('Alice Again'), findsOneWidget);
    expect(find.text('Token 有效'), findsOneWidget, reason: '检测结果要有反馈');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    api.results['token-a'] = const TokenProbeResult.failure(
      TokenProbeFailure.rejected,
      message: 'Token 无效或已过期',
    );
    await tester.tap(find.byKey(accountRecheckKey('a1')));
    await tester.pumpAndSettle();

    expect(find.text('已过期'), findsOneWidget);
    expect(find.text('Token 无效或已过期'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('a duplicate import is reported as present, not invalid', (
    tester,
  ) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
    ], 'a1');
    await _pumpAccountPage(tester, service: service);

    await tester.tap(find.byKey(accountImportButtonKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(accountImportFieldKey), 'token-a');
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();

    expect(find.text('该 Token 已在账号列表中，无需重复导入'), findsOneWidget);
    expect(find.text('Token 无效或已过期'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('deletes a non-current account without changing the current one',
      (tester) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
      _account(id: 'b1', token: 'token-b', name: 'Bob'),
    ], 'a1');
    await _pumpAccountPage(tester, service: service);

    await tester.ensureVisible(find.byKey(accountDeleteKey('b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(accountDeleteKey('b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(service.currentAccountId, 'a1');
    expect(find.byKey(accountTileKey('b1')), findsNothing);
    expect(find.byKey(accountTileKey('a1')), findsOneWidget);
  });

  testWidgets('deletes the current account and selects the first remaining', (
    tester,
  ) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
      _account(id: 'b1', token: 'token-b', name: 'Bob'),
    ], 'a1');
    var homeOpened = 0;
    final app = AppController(
      accountService: service,
      onOpenHome: () => homeOpened++,
      onOpenLogin: () {},
    );
    Get.put(
      AccountController(accountService: service, appController: app),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        home: const MediaQuery(
          data: MediaQueryData(size: Size(400, 900)),
          child: AccountPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(accountDeleteKey('a1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(service.currentAccountId, 'b1');
    expect(homeOpened, 1);
  });

  testWidgets('deletes the last account and returns to login', (tester) async {
    final service = await _serviceWith([
      _account(id: 'a1', token: 'token-a', name: 'Alice'),
    ], 'a1');
    var loginOpened = 0;
    final app = AppController(
      accountService: service,
      onOpenHome: () {},
      onOpenLogin: () => loginOpened++,
    );
    Get.put(
      AccountController(accountService: service, appController: app),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        home: const MediaQuery(
          data: MediaQueryData(size: Size(400, 900)),
          child: AccountPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(accountDeleteKey('a1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(service.current, isNull);
    expect(loginOpened, 1);
  });
}
