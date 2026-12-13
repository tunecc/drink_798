import 'dart:async';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/water_estimate.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/services/water_estimate_store.dart';

class FakeRecordsApiService extends DrinkApiService {
  FakeRecordsApiService({
    this.overviews = const {},
    this.scoreLogs = const {},
    this.billPages = const {},
    this.billDetails = const {},
    this.detailFailures = const {},
    this.overviewFailureFor = const {},
  }) : super.test();

  /// token → data（`accScoreRsp` 所在对象）。
  final Map<String, Map<String, dynamic>> overviews;
  final Map<String, List<Map<String, dynamic>>> scoreLogs;

  /// appToken → page → data（数组或包装对象）。
  final Map<String, Map<int, Object>> billPages;
  final Map<String, Map<String, dynamic>> billDetails;

  /// 这些账单的明细请求固定失败。
  final Set<String> detailFailures;

  /// 列表出现过的账单；未显式提供明细时按列表字段合成，便于验证自动补明细。
  final Map<String, Map<String, dynamic>> _servedBills = {};

  /// 这些 token 的积分概览返回失败。
  final Set<String> overviewFailureFor;

  final Map<String, int> overviewCalls = {};
  final Map<String, int> scoreLogCalls = {};
  final Map<String, int> billCalls = {};
  final Map<String, String> billDetailCalls = {};

  Completer<ApiDataResult>? overviewGate;

  @override
  Future<ApiDataResult> scoreOverviewForToken(
    String token, {
    bool appToken = false,
  }) async {
    overviewCalls[token] = (overviewCalls[token] ?? 0) + 1;
    if (overviewGate != null && token == overviewGateToken) {
      return overviewGate!.future;
    }
    if (overviewFailureFor.contains(token)) {
      return const ApiDataResult(
        success: false,
        code: -99,
        message: '登录已失效',
      );
    }
    return ApiDataResult(
      success: true,
      code: 0,
      data: overviews[token] ?? const <String, dynamic>{},
    );
  }

  String? overviewGateToken;

  @override
  Future<ApiDataResult> scoreLogsForToken(
    String token, {
    bool appToken = false,
  }) async {
    scoreLogCalls[token] = (scoreLogCalls[token] ?? 0) + 1;
    return ApiDataResult(
      success: true,
      code: 0,
      data: scoreLogs[token] ?? const <Map<String, dynamic>>[],
    );
  }

  @override
  Future<ApiDataResult> billListForToken(
    String appToken, {
    int page = 0,
  }) async {
    billCalls[appToken] = (billCalls[appToken] ?? 0) + 1;
    final pages = billPages[appToken];
    if (pages == null) {
      return ApiDataResult(
        success: true,
        code: 0,
        data: const <Map<String, dynamic>>[],
      );
    }
    final data = pages[page] ?? const <Map<String, dynamic>>[];
    if (data is List) {
      for (final item in data) {
        if (item is Map && item['id'] is String) {
          _servedBills[item['id'] as String] = Map<String, dynamic>.from(item);
        }
      }
    }
    return ApiDataResult(success: true, code: 0, data: data);
  }

  @override
  Future<ApiDataResult> billDetailForToken(
    String appToken,
    String billId,
  ) async {
    billDetailCalls[billId] = appToken;
    if (detailFailures.contains(billId)) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '支付明细获取失败',
      );
    }
    final detail = billDetails[billId] ?? _servedBills[billId];
    if (detail == null) {
      return const ApiDataResult(
        success: false,
        code: 1,
        message: '支付明细获取失败',
      );
    }
    return ApiDataResult(
      success: true,
      code: 0,
      data: {
        'bill': detail,
      },
    );
  }
}

class FakeRecordsAccountService extends AccountService {
  FakeRecordsAccountService({
    List<Account> accounts = const [],
    this.accountId = 'account-1',
    this.epoch = 0,
  }) : _accounts = accounts;

  final List<Account> _accounts;
  String? accountId;
  int epoch;

  @override
  List<Account> get accounts => _accounts;

  @override
  String? get currentAccountId => accountId;

  @override
  int get sessionEpoch => epoch;

  @override
  Future<void> initialize() async {}
}

class FakeEstimateStore extends WaterEstimateStore {
  FakeEstimateStore([this.value = const WaterEstimate()]);

  WaterEstimate value;
  int loads = 0;
  int saves = 0;

  @override
  Future<WaterEstimate> load() async {
    loads++;
    return value;
  }

  @override
  Future<void> save(WaterEstimate estimate) async {
    saves++;
    value = estimate;
  }
}

Account recordsAccount({
  required String id,
  String token = 'main-token',
  String appToken = 'app-token',
  String name = '',
}) {
  return Account(
    id: id,
    token: token,
    appToken: appToken,
    phone: id,
    name: name,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

Map<String, dynamic> recordsBill({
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
