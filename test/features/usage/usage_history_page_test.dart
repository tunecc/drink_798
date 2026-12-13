import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/usage/usage_history_controller.dart';
import 'package:drink_water_app/features/usage/usage_history_page.dart';

import 'fake_usage_api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 12, 12);

  tearDown(Get.reset);

  UsageHistoryController controllerFor(FakeUsageApiService api) {
    return UsageHistoryController(apiService: api, clock: () => now);
  }

  Future<void> pumpPage(
    WidgetTester tester,
    UsageHistoryController controller, {
    Size size = const Size(400, 900),
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final theme =
        brightness == Brightness.dark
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
          child: UsageHistoryPage(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders summary, records and score composition', (tester) async {
    final api = FakeUsageApiService(
      billPages: [
        [
          usageBill(
            id: 'b1',
            at: DateTime(2026, 12, 12, 9, 5),
            payment: 0.12,
            deviceName: '1栋101',
          ),
          usageBill(
            id: 'b2',
            at: DateTime(2026, 11, 3, 8),
            payment: 0.16,
            deviceName: '2栋202',
          ),
        ],
      ],
      scoreLogs: [usageScore(billId: 'b1', spend: 200)],
    );
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageSummaryCardKey), findsOneWidget);
    final summaryCard = find.byKey(usageSummaryCardKey);
    expect(
      find.descendant(of: summaryCard, matching: find.text('¥0.32')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: summaryCard, matching: find.text('¥0.48')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summaryCard, matching: find.text('1.0 L')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: summaryCard, matching: find.text('1.5 L')),
      findsOneWidget,
    );
    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
    expect(find.text('1栋101'), findsOneWidget);
    expect(find.text('2026-12-12 09:05'), findsOneWidget);
    expect(find.text('总花费 ¥0.32'), findsOneWidget);
    expect(find.text('钱包 ¥0.12 + 积分抵扣 ¥0.20（200 积分）'), findsOneWidget);
    expect(find.textContaining('仅统计已加载的 2 条记录'), findsOneWidget);
    expect(find.textContaining('水量为估算值，不区分设备'), findsOneWidget);
  });

  testWidgets('shows zero summary and empty state for no records', (
    tester,
  ) async {
    final api = FakeUsageApiService(billPages: [[]]);
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageEmptyKey), findsOneWidget);
    expect(find.text('暂无用水记录'), findsOneWidget);
    expect(find.text('¥0.00'), findsNWidgets(3));
    expect(find.text('0 ml'), findsNWidgets(3));
    expect(find.byKey(usageRetryKey), findsNothing);
  });

  testWidgets('initial failure offers retry instead of an empty state', (
    tester,
  ) async {
    final api = FakeUsageApiService(billPages: [], failingBillPages: {0});
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageRetryKey), findsOneWidget);
    expect(find.byKey(usageEmptyKey), findsNothing);
    expect(find.text('暂无用水记录'), findsNothing);

    api.failingBillPages.remove(0);
    api.billPages.add([usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))]);
    await tester.tap(find.byKey(usageRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
    expect(find.byKey(usageRetryKey), findsNothing);
  });

  testWidgets('logged out shows a prompt and sends no requests', (
    tester,
  ) async {
    final api = FakeUsageApiService(loggedIn: false);
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageLoggedOutKey), findsOneWidget);
    expect(find.text('登录后查看用水历史'), findsOneWidget);
    expect(api.billPageCalls, 0);
    expect(api.scoreLogCalls, 0);
  });

  testWidgets('load more appends and hides at the last page', (tester) async {
    final api = FakeUsageApiService(
      billPages: [
        [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
        [usageBill(id: 'b2', at: DateTime(2026, 12, 11, 9))],
      ],
    );
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageLoadMoreKey), findsOneWidget);
    await tester.tap(find.byKey(usageLoadMoreKey));
    await tester.pumpAndSettle();

    expect(find.byKey(usageRecordKey('b2')), findsOneWidget);
    expect(find.byKey(usageLoadMoreKey), findsNothing);
  });

  testWidgets('load more failure keeps records and offers retry', (
    tester,
  ) async {
    final api = FakeUsageApiService(
      billPages: [
        [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
        [usageBill(id: 'b2', at: DateTime(2026, 12, 11, 9))],
      ],
      failingBillPages: {1},
    );
    await pumpPage(tester, controllerFor(api));

    await tester.tap(find.byKey(usageLoadMoreKey));
    await tester.pumpAndSettle();

    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
    expect(find.text('加载更多失败，请重试'), findsOneWidget);
    expect(find.text('重试加载更多'), findsOneWidget);
  });

  testWidgets('score failure marks the cost as wallet-only', (tester) async {
    final api = FakeUsageApiService(
      billPages: [
        [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9), payment: 0.12)],
      ],
      scoreLogFailure: true,
    );
    await pumpPage(tester, controllerFor(api));

    expect(find.byKey(usageScoreUnavailableKey), findsOneWidget);
    expect(find.text('积分流水加载失败，费用仅含钱包支付'), findsOneWidget);
    expect(find.text('总花费 ¥0.12'), findsOneWidget);
    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
  });

  testWidgets('refresh failure keeps data and shows a prompt', (tester) async {
    final api = FakeUsageApiService(
      billPages: [
        [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
      ],
      failingBillPages: <int>{},
    );
    await pumpPage(tester, controllerFor(api));
    api.failingBillPages.add(0);

    await tester.fling(find.byType(ListView), const Offset(0, 320), 1200);
    await tester.pumpAndSettle();

    expect(find.byKey(usageRefreshErrorKey), findsOneWidget);
    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
  });

  testWidgets('dark mode, compact size and large text do not overflow', (
    tester,
  ) async {
    final api = FakeUsageApiService(
      billPages: [
        [
          usageBill(
            id: 'b1',
            at: DateTime(2026, 12, 12, 9),
            deviceName: '一栋一单元 101 号设备',
          ),
        ],
      ],
      scoreLogs: [usageScore(billId: 'b1', spend: 200)],
    );
    await pumpPage(
      tester,
      controllerFor(api),
      size: const Size(320, 640),
      brightness: Brightness.dark,
      textScale: 2.0,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(usageSummaryCardKey), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(usageRecordKey('b1')), 200);
    expect(find.byKey(usageRecordKey('b1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only main token shows device-login guidance without requests', (
    tester,
  ) async {
    final api = FakeUsageApiService();
    final controller = UsageHistoryController(
      apiService: api,
      accountService: FakeUsageAccountService(
        account: Account(
          id: 'account-1',
          token: 'main-token',
          createdAt: now,
          updatedAt: now,
        ),
      ),
      clock: () => now,
    );

    await pumpPage(tester, controller);

    expect(find.byKey(usageDeviceLoginKey), findsOneWidget);
    expect(find.text('完成设备登录后可查看用水记录'), findsOneWidget);
    expect(find.byKey(usageRetryKey), findsNothing);
    expect(api.billPageCalls, 0);
    expect(api.scoreLogCalls, 0);
  });
}
