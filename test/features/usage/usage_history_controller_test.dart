import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/features/usage/usage_history_controller.dart';

import 'fake_usage_api_service.dart';

void main() {
  final now = DateTime(2026, 12, 12, 12);

  UsageHistoryController controllerFor(FakeUsageApiService api) {
    return UsageHistoryController(
      apiService: api,
      accountService: FakeUsageAccountService(),
      clock: () => now,
    );
  }

  UsageHistoryController controllerForAccount(
    FakeUsageApiService api,
    Account account,
  ) {
    return UsageHistoryController(
      apiService: api,
      accountService: FakeUsageAccountService(account: account),
      clock: () => now,
    );
  }

  Account accountWith({String token = 'main-token', String appToken = 'app-token'}) {
    return Account(
      id: 'account-1',
      token: token,
      appToken: appToken,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('UsageHistoryController load', () {
    test('merges score deduction and builds today/month summary', () async {
      final api = FakeUsageApiService(
        billPages: [
          [
            usageBill(
              id: 'today',
              at: DateTime(2026, 12, 12, 9),
              payment: 0.12,
            ),
            usageBill(
              id: 'yesterday',
              at: DateTime(2026, 12, 11, 9),
              payment: 0.16,
            ),
          ],
        ],
        scoreLogs: [usageScore(billId: 'today', spend: 200)],
      );
      final controller = controllerFor(api);

      await controller.load();

      expect(controller.records.length, 2);
      expect(controller.records.first.billId, 'today');
      expect(controller.records.first.totalMilli, 320);
      expect(controller.records.first.waterMillilitres, 1000);
      expect(controller.summary.value!.today.totalMilli, 320);
      expect(controller.summary.value!.month.totalMilli, 480);
      expect(controller.summary.value!.recordCount, 2);
      expect(controller.hasMore.value, isFalse);
      expect(controller.initialError.value, isNull);
      expect(controller.isLoading.value, isFalse);
    });

    test('keeps records and marks partial cost when score logs fail', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9), payment: 0.12)],
        ],
        scoreLogFailure: true,
      );
      final controller = controllerFor(api);

      await controller.load();

      expect(controller.records.single.totalMilli, 120);
      expect(controller.scoreUnavailable.value, isTrue);
      expect(controller.records, isNotEmpty);
    });

    test('initial failure sets an error instead of an empty state', () async {
      final api = FakeUsageApiService(failingBillPages: {0});
      final controller = controllerFor(api);

      await controller.load();

      expect(controller.initialError.value, isNotNull);
      expect(controller.records, isEmpty);
      expect(controller.summary.value, isNull);
      expect(controller.isLoading.value, isFalse);
    });

    test('logged out sends no bill or score request', () async {
      final api = FakeUsageApiService(loggedIn: false);
      final controller = controllerFor(api);

      await controller.load();

      expect(controller.loggedOut.value, isTrue);
      expect(controller.records, isEmpty);
      expect(api.billPageCalls, 0);
      expect(api.scoreLogCalls, 0);
      expect(api.loginCalls, 1);
    });

    test('双 Token：账单用 appToken，积分流水用主 Token', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
        ],
      );
      final controller = controllerForAccount(
        api,
        accountWith(token: 'main-token', appToken: 'app-token'),
      );

      await controller.load();

      expect(api.lastBillToken, 'app-token');
      expect(api.lastBillAppToken, isTrue);
      expect(api.lastScoreLogToken, 'main-token');
      expect(api.lastScoreLogAppToken, isFalse);
      expect(controller.records, isNotEmpty);
    });

    test('仅设备 Token：积分流水回退 appToken 并使用 1,1', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
        ],
      );
      final controller = controllerForAccount(
        api,
        accountWith(token: '', appToken: 'app-token'),
      );

      await controller.load();

      expect(api.lastBillToken, 'app-token');
      expect(api.lastBillAppToken, isTrue);
      expect(api.lastScoreLogToken, 'app-token');
      expect(api.lastScoreLogAppToken, isTrue);
      expect(controller.records, isNotEmpty);
    });

    test('仅主 Token：不发账单请求并标记需要设备登录', () async {
      final api = FakeUsageApiService();
      final controller = controllerForAccount(
        api,
        accountWith(token: 'main-token', appToken: ''),
      );

      await controller.load();

      expect(api.billPageCalls, 0);
      expect(api.scoreLogCalls, 0);
      expect(controller.deviceLoginRequired.value, isTrue);
      expect(controller.initialError.value, isNull);
      expect(controller.records, isEmpty);
    });
  });

  group('UsageHistoryController pagination and refresh', () {
    test('load more appends new bills and dedupes repeated ids', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
          [
            usageBill(id: 'b2', at: DateTime(2026, 12, 11, 9)),
            usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9)),
          ],
        ],
      );
      final controller = controllerFor(api);
      await controller.load();
      expect(controller.hasMore.value, isTrue);

      await controller.loadMore();

      expect(controller.records.map((e) => e.billId), ['b1', 'b2']);
      expect(controller.summary.value!.recordCount, 2);
      expect(controller.hasMore.value, isFalse);
      expect(api.requestedPages, [0, 1]);
    });

    test('load more failure keeps loaded records and exposes retry', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'b1', at: DateTime(2026, 12, 12, 9))],
          [usageBill(id: 'b2', at: DateTime(2026, 12, 11, 9))],
        ],
        failingBillPages: {1},
      );
      final controller = controllerFor(api);
      await controller.load();

      await controller.loadMore();

      expect(controller.records.single.billId, 'b1');
      expect(controller.loadMoreError.value, isNotNull);
      expect(controller.hasMore.value, isTrue);
      expect(controller.isLoadingMore.value, isFalse);
    });

    test('refresh replaces records; failure keeps them', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'old', at: DateTime(2026, 12, 12, 9))],
        ],
        failingBillPages: <int>{},
      );
      final controller = controllerFor(api);
      await controller.load();

      api.billPages[0] = [usageBill(id: 'new', at: DateTime(2026, 12, 12, 10))];
      await controller.refreshData();
      expect(controller.records.single.billId, 'new');

      api.failingBillPages.add(0);
      await controller.refreshData();
      expect(controller.records.single.billId, 'new');
      expect(controller.refreshError.value, isNotNull);
    });
  });

  group('UsageHistoryController account isolation', () {
    test('discards a stale response after switching accounts', () async {
      final api =
          FakeUsageApiService(
              billPages: [
                [usageBill(id: 'old-account', at: DateTime(2026, 12, 12, 9))],
              ],
            )
            ..firstPageGate = Completer<BillListPage?>()
            ..firstPageStarted = Completer<void>();
      final account = FakeUsageAccountService();
      final controller = UsageHistoryController(
        apiService: api,
        accountService: account,
        clock: () => now,
      );

      final loading = controller.load();
      await api.firstPageStarted!.future;

      account
        ..accountId = 'account-2'
        ..epoch = 1;
      api.firstPageGate!.complete(
        BillListPage(
          records: [
            usageBill(id: 'old-account', at: DateTime(2026, 12, 12, 9)),
          ],
          hasMore: false,
        ),
      );
      await loading;

      expect(controller.records, isEmpty);
      expect(controller.summary.value, isNull);
      expect(controller.isLoading.value, isFalse);
    });

    test('clears old account records when reloading after a switch', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'old-account', at: DateTime(2026, 12, 12, 9))],
        ],
        failingBillPages: <int>{},
      );
      final account = FakeUsageAccountService();
      final controller = UsageHistoryController(
        apiService: api,
        accountService: account,
        clock: () => now,
      );
      await controller.load();
      expect(controller.records.single.billId, 'old-account');

      account
        ..accountId = 'account-2'
        ..epoch = 1;
      api.billPages[0] = [
        usageBill(id: 'new-account', at: DateTime(2026, 12, 12, 10)),
      ];
      await controller.load();

      expect(controller.records.single.billId, 'new-account');
      expect(
        controller.records.any((e) => e.billId == 'old-account'),
        isFalse,
      );
    });

    test('does not keep old records when the new account load fails', () async {
      final api = FakeUsageApiService(
        billPages: [
          [usageBill(id: 'old-account', at: DateTime(2026, 12, 12, 9))],
        ],
        failingBillPages: <int>{},
      );
      final account = FakeUsageAccountService();
      final controller = UsageHistoryController(
        apiService: api,
        accountService: account,
        clock: () => now,
      );
      await controller.load();
      expect(controller.records, isNotEmpty);

      account
        ..accountId = 'account-2'
        ..epoch = 1;
      api.failingBillPages.add(0);
      await controller.load();

      expect(controller.records, isEmpty);
      expect(controller.summary.value, isNull);
      expect(controller.initialError.value, isNotNull);
      expect(controller.loggedOut.value, isFalse);
    });
  });
}
