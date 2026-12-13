import 'dart:async';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';

/// 用水历史测试用 API 替身：不发包，按页返回配置的账单与积分流水。
class FakeUsageApiService extends DrinkApiService {
  FakeUsageApiService({
    this.loggedIn = true,
    this.billPages = const [],
    this.scoreLogs = const [],
    this.failingBillPages = const {},
    this.scoreLogFailure = false,
  }) : super.test();

  final bool loggedIn;
  final List<List<Map<String, dynamic>>> billPages;
  final List<Map<String, dynamic>> scoreLogs;

  /// 这些页码的账单请求返回 null（模拟失败）。
  final Set<int> failingBillPages;
  final bool scoreLogFailure;

  int billPageCalls = 0;
  int scoreLogCalls = 0;
  int loginCalls = 0;
  String? lastBillToken;
  bool? lastBillAppToken;
  String? lastScoreLogToken;
  bool? lastScoreLogAppToken;
  final List<int> requestedPages = [];

  /// 第一页账单请求挂起，用于账号切换竞态测试。
  Completer<BillListPage?>? firstPageGate;

  /// 第一页账单请求已发出时完成，避免测试在请求开始前就切换账号。
  Completer<void>? firstPageStarted;

  @override
  Future<bool> isLoggedIn() async {
    loginCalls++;
    return loggedIn;
  }

  @override
  Future<BillListPage?> billListPage({
    int page = 0,
    String? token,
    bool appToken = false,
  }) async {
    billPageCalls++;
    requestedPages.add(page);
    lastBillToken = token;
    lastBillAppToken = appToken;
    if (page == 0) firstPageStarted?.complete();
    if (firstPageGate != null && page == 0) {
      return firstPageGate!.future;
    }
    if (failingBillPages.contains(page)) return null;
    if (billPages.isEmpty) {
      return const BillListPage(records: [], hasMore: false);
    }
    final index = page < billPages.length ? page : billPages.length - 1;
    return BillListPage(
      records: billPages[index],
      hasMore: index + 1 < billPages.length,
    );
  }

  @override
  Future<List<Map<String, dynamic>>?> scoreLogList({
    String? token,
    bool appToken = false,
  }) async {
    scoreLogCalls++;
    lastScoreLogToken = token;
    lastScoreLogAppToken = appToken;
    if (scoreLogFailure) return null;
    return scoreLogs;
  }
}

/// 可切换账号与会话 epoch 的 AccountService 替身。
class FakeUsageAccountService extends AccountService {
  FakeUsageAccountService({
    this.accountId = 'account-1',
    this.epoch = 0,
    this.account,
  });

  String? accountId;
  int epoch;

  /// 非 null 时模拟一个带 Token 的当前账号；null 保留旧的兼容通道。
  final Account? account;

  @override
  Account? get current => account;

  @override
  String? get currentAccountId => accountId;

  @override
  int get sessionEpoch => epoch;

  @override
  Future<void> initialize() async {}
}

Map<String, dynamic> usageBill({
  required String id,
  required DateTime at,
  double payment = 0.12,
  String deviceName = '1栋101',
}) {
  return {
    'id': id,
    'type': 91,
    'status': 3,
    'cata': 6,
    'payment': payment,
    'utime': at.millisecondsSinceEpoch,
    'dev': {'id': 'dev-1', 'name': deviceName},
  };
}

Map<String, dynamic> usageScore({
  required String billId,
  required int spend,
  String id = '',
}) {
  return {
    if (id.isNotEmpty) 'id': id,
    'type': 107,
    'data': {'sn': billId, 'spend': spend},
  };
}
