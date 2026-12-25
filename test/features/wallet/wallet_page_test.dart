import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:drink_water_app/core/models/wallet.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/core/theme/water_motion.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/shared/water_ui.dart';
import 'package:drink_water_app/features/wallet/wallet_controller.dart';
import 'package:drink_water_app/features/wallet/wallet_page.dart';

import 'fake_wallet_services.dart';

/// 永远不会完成的钱包接口：把页面钉在首屏加载态，用来断言骨架屏。
class _PendingWalletApi extends FakeWalletApiService {
  _PendingWalletApi() : super(walletData: walletData());

  @override
  Future<ApiDataResult> walletOwnerForToken(String appToken) =>
      Completer<ApiDataResult>().future;

  @override
  Future<ApiDataResult> appScoreForToken(String appToken) =>
      Completer<ApiDataResult>().future;
}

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

  testWidgets('first load shows the water skeleton instead of a spinner', (
    tester,
  ) async {
    final api = _PendingWalletApi();
    final controller = WalletController(
      apiService: api,
      accountService: FakeWalletAccountService(walletAccount()),
      alipayService: FakeAlipayService(
        const AlipayOutcome(AlipayResultKind.success, '充值成功'),
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        home: WalletPage(controller: controller),
      ),
    );
    await tester.pump();

    expect(find.byKey(walletSkeletonKey), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(walletSkeletonKey), findsOneWidget);
    controller.onClose();
  });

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

  testWidgets('wallet and product selection animate their themed check mark', (
    tester,
  ) async {
    await pumpPage(tester);
    final walletCard = find.byKey(walletCardKey('ep-1', 'owner-1'));
    final productCard = find.byKey(walletProductKey('p1'));

    WaterSelectionMark markIn(Finder card) => tester.widget<WaterSelectionMark>(
      find.descendant(of: card, matching: find.byType(WaterSelectionMark)),
    );

    expect(markIn(walletCard).selected, isTrue);
    expect(markIn(productCard).selected, isFalse);

    await tester.tap(productCard);
    await tester.pump(const Duration(milliseconds: 100));

    expect(markIn(productCard).selected, isTrue);
    final animated = tester.widget<AnimatedContainer>(
      find
          .descendant(of: productCard, matching: find.byType(AnimatedContainer))
          .first,
    );
    expect(animated.duration, WaterMotion.normal);
  });

  testWidgets('recharge confirmation is a bottom sheet with the full summary', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.byKey(walletProductKey('p1')));
    await tester.pump();

    await tester.tap(find.byKey(walletRechargeKey));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(find.text('支付金额'), findsOneWidget);
    expect(find.text('到账钱包'), findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('¥9.90')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('主钱包')),
      findsOneWidget,
    );
    expect(find.byKey(walletRechargeConfirmKey), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(walletRechargeConfirmKey), findsNothing);
  });

  testWidgets('exchange confirmation uses the same sheet and submits once', (
    tester,
  ) async {
    final controller = await pumpPage(tester);
    await tester.ensureVisible(find.byKey(walletExchangeSubmitKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(walletExchangeSubmitKey));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('兑换档位'), findsOneWidget);
    expect(find.text('消耗积分'), findsOneWidget);
    expect(find.text('兑换金额'), findsOneWidget);
    expect(find.text('100 积分 × 1 份'), findsOneWidget);

    await tester.tap(find.byKey(walletExchangeConfirmKey));
    await tester.pumpAndSettle();

    expect(controller.message.value, contains('兑换'));
    expect(controller.exchangeInProgress.value, isFalse);
  });

  testWidgets('missing app token explains and offers account management', (
    tester,
  ) async {
    await pumpPage(tester, appToken: '');
    expect(find.text('需要用水登录'), findsOneWidget);
    expect(find.byKey(walletAccountsKey), findsOneWidget);
    expect(find.byKey(walletCardKey('ep-1', 'owner-1')), findsNothing);
  });

  testWidgets('dark mode uses water palette ink instead of Material grey', (
    tester,
  ) async {
    await pumpPage(tester, brightness: Brightness.dark);
    expect(
      tester.widget<Text>(find.text('当前账号')).style?.color,
      HomeT.inkSecondaryDark,
    );
    expect(tester.widget<Text>(find.text('主钱包')).style?.color, HomeT.inkDark);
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

  testWidgets('compact dark recharge sheet keeps its summary on screen', (
    tester,
  ) async {
    await pumpPage(
      tester,
      size: const Size(320, 568),
      brightness: Brightness.dark,
      textScale: 1.3,
    );
    await tester.ensureVisible(find.byKey(walletProductKey('p1')));
    await tester.tap(find.byKey(walletProductKey('p1')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(walletRechargeKey));
    await tester.tap(find.byKey(walletRechargeKey));
    await tester.pumpAndSettle();

    expect(find.byKey(walletRechargeConfirmKey), findsOneWidget);
    expect(find.text('支付金额'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
