import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/records/score_records_controller.dart';
import 'package:drink_water_app/features/records/score_records_page.dart';
import 'package:drink_water_app/features/shared/water_ui.dart';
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
    bool settle = true,
  }) async {
    final service =
        api ??
        FakeRecordsApiService(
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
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
    expect(
      tester.widget<Text>(find.text('积分总览')).style?.color,
      HomeT.inkLight,
      reason: '摘要卡使用首页水主题墨色',
    );
  });

  testWidgets('account collapse animates its height instead of jumping', (
    tester,
  ) async {
    await pumpPage(tester);
    final cardA = find.byKey(recordsAccountCardKey('a'));
    final expandedHeight = tester.getSize(cardA).height;

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final midHeight = tester.getSize(cardA).height;
    expect(midHeight, lessThan(expandedHeight));
    expect(midHeight, greaterThan(0));

    await tester.pumpAndSettle();
    final collapsedHeight = tester.getSize(cardA).height;
    expect(collapsedHeight, lessThan(midHeight));
    expect(find.byKey(recordsCollapsedScoreKey('a')), findsOneWidget);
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
        'app-a': {
          0: [recordsBill(id: 'bill-a1', at: now)],
        },
        'app-b': {
          0: [recordsBill(id: 'bill-b1', at: now)],
        },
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
      findsOneWidget,
      reason: '折叠后标题行仍显示可用积分',
    );
    expect(find.byKey(recordsCollapsedScoreKey('a')), findsOneWidget);
    expect(find.byKey(recordsCollapsedScoreKey('b')), findsNothing);
    expect(find.byKey(recordsScoreTabKey('b')), findsOneWidget);
    expect(
      find.descendant(of: cardB, matching: find.text('100')),
      findsWidgets,
    );
    expect(api.overviewCalls, overviewCalls, reason: '折叠不重新请求数据');

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();

    expect(find.byKey(recordsScoreTabKey('a')), findsOneWidget);
    expect(find.byKey(recordsCollapsedScoreKey('a')), findsNothing);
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

  testWidgets('collapsed cards keep each account available score', (
    tester,
  ) async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-a': {
          'accScoreRsp': {'validScore': 2380, 'totalScore': 66595},
        },
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
    );
    await pumpPage(tester, api: api);

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(recordsAccountToggleKey('b')));
    await tester.pumpAndSettle();

    final summaryA = find.byKey(recordsCollapsedScoreKey('a'));
    final summaryB = find.byKey(recordsCollapsedScoreKey('b'));
    expect(summaryA, findsOneWidget);
    expect(summaryB, findsOneWidget);
    expect(
      find.descendant(of: summaryA, matching: find.text('可用积分')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summaryA, matching: find.text('2380')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summaryB, matching: find.text('100')),
      findsOneWidget,
    );
    expect(find.text('已获取 2/2 个账号 · 可用积分合计 2480'), findsOneWidget);
    expect(find.text('累计积分'), findsNothing, reason: '折叠后不展示完整概览');

    final overviewCalls = Map<String, int>.from(api.overviewCalls);
    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();
    expect(find.byKey(recordsCollapsedScoreKey('a')), findsNothing);
    expect(find.text('累计积分'), findsOneWidget);

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: summaryA, matching: find.text('2380')),
      findsOneWidget,
    );
    expect(api.overviewCalls, overviewCalls, reason: '折叠与展开不重新请求积分');
  });

  testWidgets('collapsed score shows loading then the loaded value', (
    tester,
  ) async {
    final gate = Completer<ApiDataResult>();
    final api = FakeRecordsApiService(
      overviews: {
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
    );
    api.overviewGate = gate;
    api.overviewGateToken = 'main-a';
    await pumpPage(tester, api: api, settle: false);
    await tester.pump();

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pump();

    final summaryA = find.byKey(recordsCollapsedScoreKey('a'));
    expect(
      find.descendant(of: summaryA, matching: find.text('积分加载中…')),
      findsOneWidget,
    );

    gate.complete(
      const ApiDataResult(
        success: true,
        code: 0,
        data: {
          'accScoreRsp': {'validScore': 2380},
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: summaryA, matching: find.text('2380')),
      findsOneWidget,
    );
  });

  testWidgets('collapsed score explains unavailable instead of zero', (
    tester,
  ) async {
    final api = FakeRecordsApiService(
      overviews: {
        'main-b': {
          'accScoreRsp': {'validScore': 100},
        },
      },
      overviewFailureFor: {'main-a'},
    );
    await pumpPage(tester, api: api);

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();

    final summaryA = find.byKey(recordsCollapsedScoreKey('a'));
    expect(summaryA, findsOneWidget);
    expect(
      find.descendant(of: summaryA, matching: find.text('积分不可用')),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing, reason: '不可用不能显示成 0 积分');
    expect(find.text('登录失效'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapsed score fits a 320 wide screen at textScale 1.3', (
    tester,
  ) async {
    await pumpPage(tester, size: const Size(320, 568), textScale: 1.3);

    await tester.tap(find.byKey(recordsAccountToggleKey('a')));
    await tester.pumpAndSettle();

    final summaryA = find.byKey(recordsCollapsedScoreKey('a'));
    final toggleA = find.byKey(recordsAccountToggleKey('a'));
    expect(summaryA, findsOneWidget);
    expect(toggleA, findsOneWidget);
    expect(
      tester.getRect(summaryA).right,
      lessThanOrEqualTo(tester.getRect(toggleA).left),
      reason: '积分摘要不能压住收起/展开按钮',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('bills tab shows records, stats and payment breakdown', (
    tester,
  ) async {
    final controller = await pumpPage(tester);
    final cardA = find.byKey(recordsAccountCardKey('a'));
    final tabsBefore = tester.widget<WaterPillTabs<bool>>(
      find.descendant(of: cardA, matching: find.byType(WaterPillTabs<bool>)),
    );
    expect(tabsBefore.selected, isFalse);

    await tester.tap(find.byKey(recordsBillsTabKey('a')));
    await tester.pumpAndSettle();

    final tabsAfter = tester.widget<WaterPillTabs<bool>>(
      find.descendant(of: cardA, matching: find.byType(WaterPillTabs<bool>)),
    );
    expect(tabsAfter.selected, isTrue, reason: 'pill 选中态跟随点击切换');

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
    expect(
      tester.widget<Text>(find.text('积分总览')).style?.color,
      HomeT.inkDark,
      reason: '深色模式使用水主题墨色，而不是默认 Material 灰',
    );
  });

  testWidgets('compact dark bills and expanded detail stay inside the screen', (
    tester,
  ) async {
    await pumpPage(
      tester,
      size: const Size(320, 568),
      brightness: Brightness.dark,
      textScale: 1.3,
    );
    await tester.ensureVisible(find.byKey(recordsBillsTabKey('a')));
    await tester.tap(find.byKey(recordsBillsTabKey('a')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(recordsBillRowKey('a', 'bill-a1')));
    await tester.tap(find.byKey(recordsBillRowKey('a', 'bill-a1')));
    await tester.pumpAndSettle();

    expect(find.text('积分抵扣'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
