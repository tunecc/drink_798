import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:drink_water_app/core/models/wallet.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/wallet/wallet_controller.dart';
import 'package:drink_water_app/features/wallet/wallet_page.dart';

import 'fake_wallet_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset);

  Future<WalletController> pumpPage(
    WidgetTester tester, {
    String appToken = 'app-token',
    Size size = const Size(420, 1000),
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
    FakeAlipayService? alipay,
  }) async {
    final api = FakeWalletApiService(
      walletData: walletData(),
      score: 5000,
      productsByEndpoint: {
        'ep-1': [walletProduct()],
      },
      billStatuses: {'order-1': 3},
    );
    final controller = WalletController(
      apiService: api,
      accountService: FakeWalletAccountService(
        walletAccount(appToken: appToken),
      ),
      alipayService:
          alipay ??
          FakeAlipayService(
            const AlipayOutcome(AlipayResultKind.success, '充值成功'),
          ),
    );
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GetMaterialApp(
        theme:
            brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: WalletPage(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('shows wallet, products and score exchange', (tester) async {
    await pumpPage(tester);

    expect(find.byKey(walletPageKey), findsOneWidget);
    expect(find.textContaining('测试账号'), findsOneWidget);
    expect(find.byKey(walletCardKey('ep-1', 'owner-1')), findsOneWidget);
    expect(find.text('主钱包'), findsOneWidget);
    expect(find.text('¥8.50'), findsOneWidget);
    expect(find.byKey(walletProductKey('p1')), findsOneWidget);
    expect(find.text('¥9.90'), findsOneWidget);
    expect(find.text('¥10.00'), findsOneWidget);
    expect(find.textContaining('可用积分 5000'), findsOneWidget);
  });

  testWidgets('recharge requires selection then confirms and verifies', (
    tester,
  ) async {
    await pumpPage(tester);

    final before = tester.widget<FilledButton>(find.byKey(walletRechargeKey));
    expect(before.onPressed, isNull);

    await tester.tap(find.byKey(walletProductKey('p1')));
    await tester.pump();
    final enabled = tester.widget<FilledButton>(find.byKey(walletRechargeKey));
    expect(enabled.onPressed, isNotNull);

    await tester.tap(find.byKey(walletRechargeKey));
    await tester.pumpAndSettle();
    expect(find.text('确认充值'), findsWidgets);
    await tester.tap(find.byKey(walletRechargeConfirmKey));
    await tester.pumpAndSettle();

    expect(find.byKey(walletMessageKey), findsOneWidget);
    expect(find.text('充值订单已付款'), findsOneWidget);
    expect(find.byKey(walletPendingQueryKey), findsNothing);
  });

  testWidgets('missing app token explains and offers account management', (
    tester,
  ) async {
    await pumpPage(tester, appToken: '');
    expect(find.text('需要用水登录'), findsOneWidget);
    expect(find.byKey(walletAccountsKey), findsOneWidget);
    expect(find.byKey(walletCardKey('ep-1', 'owner-1')), findsNothing);
  });

  testWidgets('compact dark layout with large text does not overflow', (
    tester,
  ) async {
    await pumpPage(
      tester,
      size: const Size(320, 568),
      brightness: Brightness.dark,
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(walletPageKey), findsOneWidget);
  });
}
