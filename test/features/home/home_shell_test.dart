import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/account_balance.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/account/account_page.dart';
import 'package:drink_water_app/features/home/home_controller.dart';
import 'package:drink_water_app/features/home/home_page.dart';
import 'package:drink_water_app/features/shared/water_notice.dart';

import 'fake_home_api_service.dart';

const _twoDevices = [
  {'id': '101', 'name': '1栋101'},
  {'id': '102', 'name': '1栋102'},
];

Account _account({
  String id = 'a1',
  String name = 'Alice',
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: 'uid-$id',
    eid: 'eid-$id',
    phone: '13800000001',
    name: name,
    token: 'token-$id',
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

Future<(AccountService, FakeHomeApiService)> _pumpHomeShell(
  WidgetTester tester, {
  Size size = const Size(400, 900),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
  AccountStatus status = AccountStatus.active,
  FakeHomeApiService? api,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final fakeApi = api ?? FakeHomeApiService(devices: _twoDevices);
  final store = AccountStore();
  await store.load();
  final account = _account(status: status);
  await store.replaceAll([account], currentId: account.id);
  final accountService = AccountService(store: store, apiService: fakeApi);
  await accountService.initialize();
  Get.put(accountService);
  Get.put(HomeController(apiService: fakeApi, accountService: accountService));

  final theme = brightness == Brightness.dark
      ? AppTheme.darkTheme
      : AppTheme.lightTheme;
  await tester.pumpWidget(
    GetMaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: const HomePage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
  return (accountService, fakeApi);
}

/// 先把时间推过结算上报的轮询窗口（每 2 秒一次，最多 5 次），再把轻提示
/// 收干净；退场动画要到时长之后的那一帧才算结束，固定多推 1 毫秒。
Future<void> _dismissSnack(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 900));
  }
  final done = WaterNotice.dismissAll();
  await tester.pump();
  await tester.pump(WaterNotice.exitDuration + const Duration(milliseconds: 1));
  await tester.pump();
  await done;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  testWidgets('top bar exposes status pill, account avatar and settings', (
    tester,
  ) async {
    await _pumpHomeShell(tester);

    expect(find.byKey(statusPillKey), findsOneWidget);
    expect(find.text('准备就绪'), findsOneWidget);
    expect(find.text('智能饮水'), findsNothing);
    expect(find.byKey(const Key('statusCard')), findsNothing);
    expect(find.byKey(accountEntryKey), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
    expect(find.byTooltip('刷新'), findsNothing);
    await _dismissSnack(tester);
  });

  testWidgets('account avatar opens account management', (tester) async {
    await _pumpHomeShell(tester);

    await tester.tap(find.byKey(accountEntryKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(accountPageKey), findsOneWidget);
    await tester.tap(find.byKey(accountBackKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(accountPageKey), findsNothing);
    await _dismissSnack(tester);
  });

  testWidgets('expired account carries a visible marker', (tester) async {
    await _pumpHomeShell(tester, status: AccountStatus.expired);

    expect(find.byKey(accountExpiredMarkerKey), findsOneWidget);
    await _dismissSnack(tester);
  });

  testWidgets('drinking moves the accent and progress bar into the pill', (
    tester,
  ) async {
    await _pumpHomeShell(tester);
    final controller = Get.find<HomeController>();

    expect(find.byKey(statusProgressKey), findsNothing);

    controller.isDrinking.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(find.text('正在接水中'), findsOneWidget);
    expect(find.byKey(statusProgressKey), findsOneWidget);

    controller.isDrinking.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(find.text('准备就绪'), findsOneWidget);
    expect(find.byKey(statusProgressKey), findsNothing);
    await _dismissSnack(tester);
  });

  testWidgets('settings no longer offers device refresh; pulling refreshes', (
    tester,
  ) async {
    final (_, api) = await _pumpHomeShell(tester);
    final before = api.deviceListCalls;

    await tester.fling(find.byType(ListView), const Offset(0, 320), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(api.deviceListCalls, before + 1);

    await tester.tap(find.byTooltip('设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(settingsSheetKey), findsOneWidget);
    expect(find.text('账号管理'), findsOneWidget);
    expect(find.text('刷新设备'), findsNothing);
    await _dismissSnack(tester);
  });

  testWidgets('balance strip keeps score and money on one line when it fits', (
    tester,
  ) async {
    await _pumpHomeShell(
      tester,
      api: FakeHomeApiService(
        devices: _twoDevices,
        balanceSequence: [
          const AccountBalance(walletYuan: 9.9, score: 100),
        ],
      ),
    );

    final score = find.text('100');
    final money = find.text('≈¥0.10');
    expect(score, findsOneWidget);
    expect(money, findsOneWidget);
    expect(
      (tester.getCenter(score).dy - tester.getCenter(money).dy).abs(),
      lessThan(2.0),
      reason: '常规宽度下积分金额应和点数同一行',
    );
    expect(
      tester.getSize(find.byKey(balanceSectionKey)).height,
      lessThanOrEqualTo(64),
      reason: '余额条仍占着旧高度',
    );
    await _dismissSnack(tester);
  });

  testWidgets('narrow large-text layout wraps the amount and does not overflow', (
    tester,
  ) async {
    await _pumpHomeShell(
      tester,
      size: const Size(320, 568),
      textScale: 1.3,
      api: FakeHomeApiService(
        devices: _twoDevices,
        balanceSequence: [
          const AccountBalance(walletYuan: 9.9, score: 123456),
        ],
      ),
    );

    expect(find.byKey(statusPillKey), findsOneWidget);
    expect(find.byKey(accountEntryKey), findsOneWidget);
    expect(find.byTooltip('设置'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: '紧凑顶部布局溢出');

    final score = find.text('123456');
    final money = find.text('≈¥123.46');
    expect(score, findsOneWidget);
    expect(money, findsOneWidget);
    expect(
      (tester.getCenter(score).dy - tester.getCenter(money).dy).abs(),
      greaterThan(4.0),
      reason: '窄宽下积分金额应换行',
    );
    await _dismissSnack(tester);
  });
}
