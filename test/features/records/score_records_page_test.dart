import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/records/score_records_controller.dart';
import 'package:drink_water_app/features/records/score_records_page.dart';
import 'package:drink_water_app/features/wallet/wallet_controller.dart';
import 'package:drink_water_app/features/wallet/wallet_page.dart';

import '../wallet/fake_wallet_services.dart';
import 'fake_score_records_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 13, 12);

  tearDown(Get.reset);

  Future<ScoreRecordsController> pumpPage(
    WidgetTester tester, {
    Size size = const Size(500, 1200),
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
    FakeRecordsApiService? api,
  }) async {
    final service = api ?? FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 2380, 'totalScore': 66595},
        },
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
      scoreLogs: {
        'main-a': [
          {
            'id': 'log-a',
            'type': 107,
            'ctime': now.millisecondsSinceEpoch ~/ 1000,
            'data': {'spend': 200, 'sn': 'bill-a1'},
          },
        ],
        'main-b': const [],
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-a1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0,
            ),
          ],
        },
      },
      billDetails: {
        'bill-a1': {
          'id': 'bill-a1',
          'type': 91,
          'cata': 6,
          'status': 3,
          'payment': 0,
          'promo': {'type': 4},
          'discount': 0.32,
        },
      },
    );
    final controller = ScoreRecordsController(
      apiService: service,
      accountService: FakeRecordsAccountService(
        accounts: [
          recordsAccount(id: 'a', token: 'main-a', appToken: 'app-a'),
          recordsAccount(id: 'b', token: 'main-b', appToken: ''),
        ],
      ),
      estimateStore: FakeEstimateStore(),
      clock: () => now,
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
          child: ScoreRecordsPage(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('shows account cards, score overview and logs', (tester) async {
    await pumpPage(tester);

    expect(find.byKey(recordsPageKey), findsOneWidget);
    expect(find.byKey(recordsAccountCardKey('a')), findsOneWidget);
    expect(find.byKey(recordsAccountCardKey('b')), findsOneWidget);
    expect(find.text('已获取 2/2 个账号 · 可用积分合计 2480'), findsOneWidget);
    expect(find.text('2380'), findsOneWidget);
    expect(find.text('≈¥2.38'), findsOneWidget);
    expect(find.text('66595'), findsOneWidget);
    expect(find.text('≈¥66.60'), findsOneWidget);
    expect(find.text('接水积分消费'), findsOneWidget);
    expect(find.text('-200'), findsOneWidget);
  });

  testWidgets('account cards start expanded and collapse independently', (
    tester,
  ) async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 2380},
        },
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
      billPages: {
        'app-a': {0: [recordsBill(id: 'bill-a1', at: now)]},
        'app-b': {0: [recordsBill(id: 'bill-b1', at: now)]},
      },
    );
    await pumpPage(tester, api: api);

    expect(find.byKey(recordsScoreTabKey('a')), findsOneWidget);
    expect(find.byKey(recordsScoreTabKey('b')), findsOneWidget);
    expect(find.byKey(recordsAccountToggleKey('a')), findsOneWidget);
    expect(find.byKey(recordsAccountToggleKey('b')), findsOneWidget);

    final overviewCalls = Map<String, int>.from(api.overviewCalls);
    final cardA = find.byKey(recordsAccountCardKey('a'));
    final cardB = find.byKey(recordsAccountCardKey('b'));

    await tester.tap(find.byKey(recordsBillsTabKey('a')));
    await tester.pumpAndSettle();
    final billRow = find.byKey(recordsBillRowKey('a', 'bill-a1'));
    expect(billRow, findsOneWidget);
    await tester.tap(billRow);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: billRow,
        matching: find.byIcon(Ionicons.chevron_up_outline),
      ),
      findsOneWidget,
    );
    final billCalls = Map<String, int>.from(api.billCalls);

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();

    expect(cardA, findsOneWidget);
    expect(find.byKey(recordsScoreTabKey('a')), findsNothing);
    expect(
      find.descendant(of: cardA, matching: find.text('2380')),
      findsNothing,
    );
    expect(find.byKey(recordsScoreTabKey('b')), findsOneWidget);
    expect(
      find.descendant(of: cardB, matching: find.text('100')),
      findsWidgets,
    );
    expect(api.overviewCalls, overviewCalls, reason: '折叠不重新请求数据');

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();

    expect(find.byKey(recordsScoreTabKey('a')), findsOneWidget);
    expect(
      find.descendant(of: cardA, matching: find.text('2380')),
      findsWidgets,
    );
    expect(find.byKey(recordsBillsTabKey('a')), findsOneWidget);
    expect(billRow, findsOneWidget, reason: '恢复后仍停留在接水消费页签');
    expect(
      find.descendant(
        of: billRow,
        matching: find.byIcon(Ionicons.chevron_up_outline),
      ),
      findsOneWidget,
      reason: '恢复后账单仍保持展开',
    );
    expect(api.billCalls, billCalls, reason: '折叠与恢复不重新加载账单');
    expect(api.overviewCalls, overviewCalls);
  });

  testWidgets('bills tab shows records, stats and payment breakdown', (
    tester,
  ) async {
    final controller = await pumpPage(tester);

    await tester.tap(find.byKey(recordsBillsTabKey('a')));
    await tester.pumpAndSettle();

    expect(find.byKey(recordsBillRowKey('a', 'bill-a1')), findsOneWidget);
    expect(find.text('今日'), findsOneWidget);
    expect(find.text('¥0.32'), findsWidgets, reason: '自动补齐明细后显示总花费');
    expect(find.text('¥0.00'), findsNothing);
    expect(find.text('--'), findsNothing);
    expect(controller.states.first.consumptionSummary?.today.totalMilli, 320);

    await tester.tap(find.byKey(recordsBillRowKey('a', 'bill-a1')));
    await tester.pumpAndSettle();

    expect(find.text('积分抵扣'), findsOneWidget);
    expect(find.text('320 积分 · ¥0.32'), findsOneWidget);
  });

  testWidgets('account without app token explains instead of empty bills', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.ensureVisible(find.byKey(recordsBillsTabKey('b')));
    await tester.tap(find.byKey(recordsBillsTabKey('b')));
    await tester.pumpAndSettle();

    expect(find.text('完成设备登录后可查看接水记录'), findsOneWidget);
    expect(find.text('暂无已完成的接水记录'), findsNothing);
  });

  testWidgets('returning from wallet reloads account records', (tester) async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 10},
        },
      },
      billPages: {
        'app-a': {
          0: [
            recordsBill(
              id: 'bill-a1',
              at: DateTime(2026, 12, 13, 9),
              payment: 0.12,
            ),
          ],
        },
      },
    );
    await pumpPage(tester, api: api);
    Get.put(
      WalletController(
        apiService: FakeWalletApiService(
          walletData: walletData(),
          productsByEndpoint: {
            'ep-1': [walletProduct()],
          },
        ),
        accountService: FakeWalletAccountService(walletAccount()),
        alipayService: FakeAlipayService(),
      ),
    );
    expect(api.billCalls['app-a'], 1);

    await tester.tap(find.byKey(recordsWalletKey));
    await tester.pumpAndSettle();
    expect(find.byKey(walletPageKey), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(api.billCalls['app-a'], 2, reason: '充值/兑换后返回记录页应重新加载');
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
    expect(find.byKey(recordsAccountCardKey('a')), findsOneWidget);
  });
}
