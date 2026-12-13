import 'dart:async';

import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/models/score_records.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../../core/services/account_service.dart';
import '../../core/services/drink_api_service.dart';
import '../../core/services/water_estimate_store.dart';

/// 单个账号在记录页上的完整状态。
class AccountRecordsState {
  const AccountRecordsState({
    required this.account,
    this.overview,
    this.logs = const <ScoreLogEntry>[],
    this.overviewLoading = false,
    this.logsLoading = false,
    this.overviewFailed = false,
    this.logsFailed = false,
    this.loggedOut = false,
    this.scoreMessage,
    this.bills = const <WaterBillEntry>[],
    this.billsLoading = false,
    this.billsFailed = false,
    this.billsLoaded = false,
    this.hasMore = false,
    this.billPage = 0,
    this.billsMessage,
    this.payments = const <String, PaymentBreakdown>{},
    this.paymentErrors = const <String, String>{},
    this.paymentLoading = const <String>{},
    this.consumptionSummary,
  });

  final Account account;

  /// 积分概览；null 表示不可用（失败或未登录），不能当作 0 积分。
  final ScoreOverview? overview;
  final List<ScoreLogEntry> logs;
  final bool overviewLoading;
  final bool logsLoading;
  final bool overviewFailed;
  final bool logsFailed;
  final bool loggedOut;
  final String? scoreMessage;

  final List<WaterBillEntry> bills;
  final bool billsLoading;
  final bool billsFailed;

  /// 是否已成功取得至少一页账单；未取得时统计显示 `--`。
  final bool billsLoaded;
  final bool hasMore;
  final int billPage;
  final String? billsMessage;

  final Map<String, PaymentBreakdown> payments;
  final Map<String, String> paymentErrors;
  final Set<String> paymentLoading;
  final WaterUsageSummary? consumptionSummary;

  bool get hasAppToken => account.appToken.isNotEmpty;

  bool get hasMainToken => account.token.isNotEmpty;

  bool get scoreLoading => overviewLoading || logsLoading;

  AccountRecordsState copyWith({
    ScoreOverview? overview,
    bool clearOverview = false,
    List<ScoreLogEntry>? logs,
    bool? overviewLoading,
    bool? logsLoading,
    bool? overviewFailed,
    bool? logsFailed,
    bool? loggedOut,
    String? scoreMessage,
    bool clearScoreMessage = false,
    List<WaterBillEntry>? bills,
    bool? billsLoading,
    bool? billsFailed,
    bool? billsLoaded,
    bool? hasMore,
    int? billPage,
    String? billsMessage,
    bool clearBillsMessage = false,
    Map<String, PaymentBreakdown>? payments,
    Map<String, String>? paymentErrors,
    Set<String>? paymentLoading,
    WaterUsageSummary? consumptionSummary,
    bool clearSummary = false,
  }) {
    return AccountRecordsState(
      account: account,
      overview: clearOverview ? null : (overview ?? this.overview),
      logs: logs ?? this.logs,
      overviewLoading: overviewLoading ?? this.overviewLoading,
      logsLoading: logsLoading ?? this.logsLoading,
      overviewFailed: overviewFailed ?? this.overviewFailed,
      logsFailed: logsFailed ?? this.logsFailed,
      loggedOut: loggedOut ?? this.loggedOut,
      scoreMessage: clearScoreMessage
          ? null
          : (scoreMessage ?? this.scoreMessage),
      bills: bills ?? this.bills,
      billsLoading: billsLoading ?? this.billsLoading,
      billsFailed: billsFailed ?? this.billsFailed,
      billsLoaded: billsLoaded ?? this.billsLoaded,
      hasMore: hasMore ?? this.hasMore,
      billPage: billPage ?? this.billPage,
      billsMessage: clearBillsMessage
          ? null
          : (billsMessage ?? this.billsMessage),
      payments: payments ?? this.payments,
      paymentErrors: paymentErrors ?? this.paymentErrors,
      paymentLoading: paymentLoading ?? this.paymentLoading,
      consumptionSummary: clearSummary
          ? null
          : (consumptionSummary ?? this.consumptionSummary),
    );
  }
}

/// 驱动“积分与消费记录”页：按本地账号并行读取积分与账单。
class ScoreRecordsController extends GetxController {
  ScoreRecordsController({
    DrinkApiService? apiService,
    AccountService? accountService,
    WaterEstimateStore? estimateStore,
    DateTime Function()? clock,
    WaterEstimate initialEstimate = const WaterEstimate(),
  }) : _api = apiService ?? DrinkApiService(),
       _accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : null),
       _estimateStore = estimateStore ?? WaterEstimateStore(),
       _clock = clock ?? DateTime.now,
       estimate = initialEstimate.obs;

  final DrinkApiService _api;
  final AccountService? _accountService;
  final WaterEstimateStore _estimateStore;
  final DateTime Function() _clock;

  final RxList<AccountRecordsState> states = <AccountRecordsState>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool noAccounts = false.obs;
  final RxnString pageError = RxnString();
  final Rx<WaterEstimate> estimate;

  int _generation = 0;

  int get _epoch => _accountService?.sessionEpoch ?? 0;

  bool _stillCurrent(int generation, int epoch) =>
      generation == _generation &&
      (_accountService == null || _accountService.sessionEpoch == epoch);

  int _indexOf(String accountId) =>
      states.indexWhere((state) => state.account.id == accountId);

  /// 首次加载或重试：重新读取账号列表并并行查询。
  Future<void> load() async {
    if (isLoading.value) return;
    await _accountService?.initialize();
    final epoch = _epoch;
    final generation = ++_generation;
    isLoading.value = true;
    pageError.value = null;
    try {
      try {
        estimate.value = await _estimateStore.load();
      } catch (_) {
        // 读取失败保留当前比例。
      }
      final accounts = _accountService?.accounts ?? const <Account>[];
      if (accounts.isEmpty) {
        states.clear();
        noAccounts.value = true;
        return;
      }
      noAccounts.value = false;
      states.assignAll(
        accounts.map(
          (account) => AccountRecordsState(
            account: account,
            overviewLoading: account.token.isNotEmpty ||
                account.appToken.isNotEmpty,
            logsLoading: account.token.isNotEmpty ||
                account.appToken.isNotEmpty,
            billsLoading: account.appToken.isNotEmpty,
            billsMessage: account.appToken.isEmpty
                ? '完成设备登录后可查看接水记录'
                : null,
          ),
        ),
      );
      if (!_stillCurrent(generation, epoch)) return;

      await Future.wait([
        for (var index = 0; index < accounts.length; index++) ...[
          _loadScores(index, generation, epoch),
          if (accounts[index].appToken.isNotEmpty)
            _loadBillPage(index, generation, epoch, page: 0),
        ],
      ]);
    } catch (_) {
      if (_stillCurrent(generation, epoch)) {
        pageError.value = '记录加载失败，请重试';
      }
    } finally {
      if (generation == _generation) isLoading.value = false;
    }
  }

  /// 下拉刷新。
  Future<void> refreshData() async {
    if (isLoading.value) return;
    await load();
  }

  Future<void> _loadScores(int index, int generation, int epoch) async {
    final state = states[index];
    final account = state.account;
    final token = account.token.isNotEmpty
        ? account.token
        : account.appToken;
    final useAppToken = account.token.isEmpty;
    if (token.isEmpty) {
      _update(index, generation, epoch, (current) {
        return current.copyWith(
          overviewLoading: false,
          logsLoading: false,
          overviewFailed: true,
          logsFailed: true,
          scoreMessage: '账号缺少可用登录信息',
        );
      });
      return;
    }

    final overviewFuture = _api.scoreOverviewForToken(
      token,
      appToken: useAppToken,
    );
    final logsFuture = _api.scoreLogsForToken(token, appToken: useAppToken);
    final overviewResult = await overviewFuture;
    final logsResult = await logsFuture;
    if (!_stillCurrent(generation, epoch)) return;

    final overview = overviewResult.success
        ? parseScoreOverview(_scoreBody(overviewResult))
        : null;
    final logs = logsResult.success
        ? parseScoreLogs(_scoreBody(logsResult))
        : null;
    final expired = overviewResult.isSessionExpired ||
        logsResult.isSessionExpired;

    String? message;
    if (expired) {
      message = '登录已失效，请重新检测账号';
    } else if (overview == null) {
      message = overviewResult.message ?? '积分信息获取失败';
    } else if (logs == null) {
      message = logsResult.message ?? '积分记录获取失败，请下拉重试';
    } else if (logs.isEmpty) {
      message = '暂无积分变动';
    } else {
      message = '最近 ${logs.length} 条积分记录';
    }

    _update(index, generation, epoch, (current) {
      return current.copyWith(
        overview: overview,
        clearOverview: overview == null,
        logs: logs ?? const <ScoreLogEntry>[],
        overviewLoading: false,
        logsLoading: false,
        overviewFailed: overview == null,
        logsFailed: logs == null,
        loggedOut: expired,
        scoreMessage: message,
      );
    });
  }

  Future<void> _loadBillPage(
    int index,
    int generation,
    int epoch, {
    required int page,
  }) async {
    final state = states[index];
    final appToken = state.account.appToken;
    if (appToken.isEmpty) return;

    final result = await _api.billListForToken(appToken, page: page);
    if (!_stillCurrent(generation, epoch)) return;

    final records = result.success ? _billRecordsOf(result) : null;
    if (records == null) {
      _update(index, generation, epoch, (current) {
        return current.copyWith(
          billsLoading: false,
          billsFailed: true,
          billsMessage: result.isSessionExpired
              ? '登录已失效，请重新检测账号'
              : (result.message ?? '接水记录获取失败，请重试'),
          loggedOut: result.isSessionExpired,
        );
      });
      return;
    }

    final parsed = parseWaterBillPage(records);
    _update(index, generation, epoch, (current) {
      final merged = <String, WaterBillEntry>{
        for (final bill in current.bills) bill.billId: bill,
        for (final bill in parsed) bill.billId: bill,
      }.values.toList()
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      final hasMore = _hasMoreBills(result, records, page);
      final message = merged.isEmpty
          ? (hasMore ? '已读取的账单中暂无接水消费，可继续加载' : '暂无已完成的接水记录')
          : hasMore
          ? '已加载 ${page + 1} 页账单 · 仅显示接水消费'
          : '已加载全部可查询账单 · 仅显示接水消费';
      return current.copyWith(
        bills: merged,
        billsLoading: false,
        billsFailed: false,
        billsLoaded: true,
        hasMore: hasMore,
        billPage: page,
        billsMessage: message,
        consumptionSummary: _summarizeBills(
          merged,
          current.payments,
        ),
      );
    });

    // 列表先展示记录；支付明细随后自动补齐，避免纯积分账单显示为 ¥0.00。
    await _ensurePaymentDetails(index, generation, epoch);
  }

  /// 为尚未取得明细的账单补齐支付构成，限制并发避免集中请求。
  Future<void> _ensurePaymentDetails(
    int index,
    int generation,
    int epoch,
  ) async {
    const concurrency = 4;
    while (_stillCurrent(generation, epoch) && index < states.length) {
      final state = states[index];
      final pending = <String>[];
      for (final bill in state.bills) {
        if (pending.length >= concurrency) break;
        if (state.payments.containsKey(bill.billId) ||
            state.paymentLoading.contains(bill.billId) ||
            state.paymentErrors.containsKey(bill.billId)) {
          continue;
        }
        pending.add(bill.billId);
      }
      if (pending.isEmpty) return;
      await Future.wait([
        for (final billId in pending)
          _fetchPaymentDetail(index, generation, epoch, billId),
      ]);
    }
  }

  /// 加载指定账号的下一页账单。
  Future<void> loadMore(String accountId) async {
    final index = _indexOf(accountId);
    if (index < 0) return;
    final state = states[index];
    if (state.billsLoading || !state.hasMore) return;
    final generation = _generation;
    final epoch = _epoch;
    _update(index, generation, epoch, (current) {
      return current.copyWith(billsLoading: true, clearBillsMessage: true);
    });
    await _loadBillPage(
      index,
      generation,
      epoch,
      page: state.billPage + 1,
    );
  }

  /// 首次展开账单或重试时加载支付明细；已加载或正在加载时直接返回。
  Future<void> loadPaymentDetail(String accountId, String billId) async {
    final index = _indexOf(accountId);
    if (index < 0) return;
    await _fetchPaymentDetail(index, _generation, _epoch, billId);
  }

  Future<void> _fetchPaymentDetail(
    int index,
    int generation,
    int epoch,
    String billId,
  ) async {
    if (!_stillCurrent(generation, epoch) || index >= states.length) return;
    final state = states[index];
    if (!state.hasAppToken ||
        state.payments.containsKey(billId) ||
        state.paymentLoading.contains(billId)) {
      return;
    }
    _update(index, generation, epoch, (current) {
      return current.copyWith(
        paymentLoading: {...current.paymentLoading, billId},
        paymentErrors: {...current.paymentErrors}..remove(billId),
      );
    });

    final result = await _api.billDetailForToken(
      state.account.appToken,
      billId,
    );
    if (!_stillCurrent(generation, epoch)) return;

    PaymentBreakdown? breakdown;
    String? error;
    if (result.success) {
      try {
        breakdown = parsePaymentBreakdown(
          _scoreBody(result),
          billId: billId,
        );
      } on FormatException catch (exception) {
        error = exception.message;
      }
    } else if (result.isSessionExpired) {
      error = '登录已失效，请重新检测账号';
    } else {
      error = result.message ?? '支付明细获取失败，请重试';
    }

    _update(index, generation, epoch, (current) {
      final loading = {...current.paymentLoading}..remove(billId);
      final errors = {...current.paymentErrors}..remove(billId);
      final payments = {...current.payments};
      if (breakdown != null) {
        payments[billId] = breakdown;
      } else {
        errors[billId] = error ?? '支付明细获取失败，请重试';
      }
      return current.copyWith(
        paymentLoading: loading,
        paymentErrors: errors,
        payments: payments,
        loggedOut: result.isSessionExpired || current.loggedOut,
        consumptionSummary: _summarizeBills(current.bills, payments),
      );
    });
  }

  void _update(
    int index,
    int generation,
    int epoch,
    AccountRecordsState Function(AccountRecordsState current) transform,
  ) {
    if (!_stillCurrent(generation, epoch) ||
        index < 0 ||
        index >= states.length) {
      return;
    }
    states[index] = transform(states[index]);
  }

  /// 只有全部已加载账单都取得支付明细时才汇总，避免把未知金额算成 0。
  WaterUsageSummary? _summarizeBills(
    List<WaterBillEntry> bills,
    Map<String, PaymentBreakdown> payments,
  ) {
    if (bills.isEmpty) {
      return summarizeWaterUsage(
        const <WaterUsageRecord>[],
        _clock(),
        estimate: estimate.value,
      );
    }
    final records = <WaterUsageRecord>[];
    for (final bill in bills) {
      final payment = payments[bill.billId];
      if (payment == null) return null;
      records.add(
        WaterUsageRecord(
          billId: bill.billId,
          occurredAt: bill.occurredAt,
          deviceId: bill.deviceId,
          deviceName: bill.deviceName,
          walletMilli: bill.walletMilli,
          scorePoints: 0,
          totalMilli: payment.totalMilli,
        ),
      );
    }
    return summarizeWaterUsage(records, _clock(), estimate: estimate.value);
  }

  Map<String, dynamic>? _scoreBody(ApiDataResult result) {
    if (result.code == null) return null;
    return <String, dynamic>{
      'code': result.code,
      'msg': result.message,
      'data': result.data,
    };
  }

  List<Map<String, dynamic>>? _billRecordsOf(ApiDataResult result) {
    final data = result.data;
    if (data is List) {
      return data.whereType<Map>().map(_stringKeyMap).toList();
    }
    if (data is Map) {
      final raw = data['records'] ?? data['items'] ?? data['list'];
      if (raw is List) {
        return raw.whereType<Map>().map(_stringKeyMap).toList();
      }
    }
    return null;
  }

  bool _hasMoreBills(
    ApiDataResult result,
    List<Map<String, dynamic>> records,
    int page,
  ) {
    final data = result.data;
    if (data is Map) {
      final explicit = data['hasMore'];
      if (explicit is bool) return explicit;
      final total = data['total'];
      final size = data['size'] ?? data['pageSize'];
      if (total is num && size is num && size > 0) {
        return (page + 1) * size < total;
      }
    }
    return records.length >= _billPageSize;
  }

  Map<String, dynamic> _stringKeyMap(Map<dynamic, dynamic> value) =>
      value.map((key, value) => MapEntry('$key', value));

  static const int _billPageSize = 20;
}
