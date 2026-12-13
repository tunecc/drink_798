import 'dart:async';

import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../../core/services/account_service.dart';
import '../../core/services/drink_api_service.dart';
import '../../core/services/water_estimate_store.dart';

/// 驱动用水历史页：读取账单与积分流水、合并费用、分页与刷新。
///
/// 所有异步结果都绑定发起请求时的账号；切换账号后旧响应不会写回。
class UsageHistoryController extends GetxController {
  UsageHistoryController({
    DrinkApiService? apiService,
    AccountService? accountService,
    DateTime Function()? clock,
    WaterEstimateStore? estimateStore,
    WaterEstimate initialEstimate = const WaterEstimate(),
  }) : _api = apiService ?? DrinkApiService(),
       _accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : null),
       _clock = clock ?? DateTime.now,
       _estimateStore = estimateStore ?? WaterEstimateStore(),
       _initialEstimate = initialEstimate;

  final DrinkApiService _api;
  final AccountService? _accountService;
  final DateTime Function() _clock;
  final WaterEstimateStore _estimateStore;
  final WaterEstimate _initialEstimate;

  final RxList<WaterUsageRecord> records = <WaterUsageRecord>[].obs;
  final Rxn<WaterUsageSummary> summary = Rxn<WaterUsageSummary>();
  final Rx<WaterEstimate> estimate = const WaterEstimate().obs;
  final RxBool isLoading = false.obs;
  final RxBool isRefreshing = false.obs;
  final RxBool isLoadingMore = false.obs;
  final RxBool hasMore = false.obs;
  final RxBool loggedOut = false.obs;
  final RxBool scoreUnavailable = false.obs;

  /// 当前账号没有设备 Token，账单与用水历史不可查询。
  final RxBool deviceLoginRequired = false.obs;
  final RxnString initialError = RxnString();
  final RxnString loadMoreError = RxnString();
  final RxnString refreshError = RxnString();

  final Map<String, WaterBillEntry> _bills = <String, WaterBillEntry>{};
  Map<String, int> _scoreSpends = const <String, int>{};
  int _page = 0;
  int _generation = 0;

  /// 当前展示的数据属于哪个会话。用于发现“跨一次加载”的账号切换：
  /// 在途响应由 [_stale] 拦截，已落地的旧账号数据则在这里清掉。
  int? _loadedEpoch;
  String? _loadedAccountId;
  bool _estimateLoaded = false;

  int get _epoch => _accountService?.sessionEpoch ?? 0;

  String? get _accountId => _accountService?.currentAccountId;

  bool _sessionChanged(int epoch, String? accountId) {
    final service = _accountService;
    if (service == null) return false;
    return service.sessionEpoch != epoch ||
        service.currentAccountId != accountId;
  }

  Account? get _currentAccount => _accountService?.current;

  /// 有账号但没有设备 Token 时，账单与用水历史都无法查询。
  bool get _missingDeviceToken {
    final account = _currentAccount;
    return account != null && account.appToken.isEmpty;
  }

  /// 账单只使用设备 Token；没有账号服务时保留旧的兼容通道。
  Future<BillListPage?> _fetchBills({int page = 0}) {
    final account = _currentAccount;
    if (account == null) return _api.billListPage(page: page);
    return _api.billListPage(
      page: page,
      token: account.appToken,
      appToken: true,
    );
  }

  /// 积分流水主 Token 优先，缺失时回退设备 Token。
  Future<List<Map<String, dynamic>>?> _fetchScoreLogs() {
    final account = _currentAccount;
    if (account == null) return _api.scoreLogList();
    if (account.token.isNotEmpty) {
      return _api.scoreLogList(token: account.token);
    }
    return _api.scoreLogList(token: account.appToken, appToken: true);
  }

  /// 账号已经切换时，先清掉旧账号已展示的数据，再加载新账号。
  ///
  /// 返回 true 表示发生了切换；[loadMore] 据此直接停止，避免把旧账号的
  /// 页码和记录继续拼到新账号上。
  bool _resetIfSessionChanged(int epoch, String? accountId) {
    if (_loadedEpoch == null) return false;
    if (_loadedEpoch == epoch && _loadedAccountId == accountId) return false;
    _clearData();
    return true;
  }

  /// 读取本地预估水量设置；读取失败时保留当前值。
  Future<void> loadEstimate() async {
    try {
      estimate.value = await _estimateStore.load();
    } catch (_) {
      if (!_estimateLoaded) estimate.value = _initialEstimate;
    }
    _estimateLoaded = true;
    if (records.isNotEmpty) _rebuild();
  }

  /// 保存设置并立即按新比例重算已加载记录。
  Future<void> saveEstimate(WaterEstimate value) async {
    estimate.value = value;
    _estimateLoaded = true;
    _rebuild();
    try {
      await _estimateStore.save(value);
    } catch (_) {
      // 本地持久化失败不阻断本次会话内的展示。
    }
  }

  /// 首次加载或重试；成功后替换全部记录与汇总。
  Future<void> load() async {
    if (isLoading.value) return;
    if (!_estimateLoaded) {
      // 设置读取不阻塞数据加载；完成后会按新比例重算已有汇总。
      unawaited(loadEstimate());
    }
    await _accountService?.initialize();
    final epoch = _epoch;
    final accountId = _accountId;
    final generation = ++_generation;
    _resetIfSessionChanged(epoch, accountId);

    isLoading.value = true;
    initialError.value = null;
    refreshError.value = null;
    try {
      final loggedIn = await _api.isLoggedIn();
      if (_stale(generation, epoch, accountId)) return;
      if (!loggedIn) {
        loggedOut.value = true;
        _clearData();
        return;
      }
      loggedOut.value = false;

      if (_missingDeviceToken) {
        deviceLoginRequired.value = true;
        _clearData();
        deviceLoginRequired.value = true;
        return;
      }
      deviceLoginRequired.value = false;

      final billsFuture = _fetchBills();
      final scoresFuture = _fetchScoreLogs();
      final billsPage = await billsFuture;
      final scoreLogs = await scoresFuture;
      if (_stale(generation, epoch, accountId)) return;

      if (billsPage == null) {
        if (records.isEmpty) {
          initialError.value = '用水记录获取失败，请重试';
        } else {
          refreshError.value = '刷新失败，已保留现有记录';
        }
        return;
      }

      _replaceBills(billsPage.records);
      _scoreSpends =
          scoreLogs == null
              ? const <String, int>{}
              : scoreSpendByBillId(scoreLogs);
      scoreUnavailable.value = scoreLogs == null;
      _page = 0;
      _rebuild();
      hasMore.value = billsPage.hasMore;
      _loadedEpoch = epoch;
      _loadedAccountId = accountId;
    } catch (_) {
      if (!_stale(generation, epoch, accountId)) {
        if (records.isEmpty) {
          initialError.value = '用水记录获取失败，请重试';
        } else {
          refreshError.value = '刷新失败，已保留现有记录';
        }
      }
    } finally {
      isLoading.value = false;
    }
  }

  /// 下拉刷新：成功替换第一页，失败保留已有数据。
  Future<void> refreshData() async {
    if (isRefreshing.value || isLoading.value) return;
    final epoch = _epoch;
    final accountId = _accountId;
    final generation = ++_generation;
    _resetIfSessionChanged(epoch, accountId);

    isRefreshing.value = true;
    refreshError.value = null;
    try {
      final loggedIn = await _api.isLoggedIn();
      if (_stale(generation, epoch, accountId)) return;
      if (!loggedIn) {
        loggedOut.value = true;
        _clearData();
        return;
      }

      if (_missingDeviceToken) {
        deviceLoginRequired.value = true;
        _clearData();
        deviceLoginRequired.value = true;
        return;
      }
      deviceLoginRequired.value = false;

      final billsFuture = _fetchBills();
      final scoresFuture = _fetchScoreLogs();
      final billsPage = await billsFuture;
      final scoreLogs = await scoresFuture;
      if (_stale(generation, epoch, accountId)) return;

      if (billsPage == null) {
        if (records.isEmpty) {
          initialError.value = '用水记录获取失败，请重试';
        } else {
          refreshError.value = '刷新失败，已保留现有记录';
        }
        return;
      }

      _replaceBills(billsPage.records);
      _scoreSpends =
          scoreLogs == null
              ? const <String, int>{}
              : scoreSpendByBillId(scoreLogs);
      scoreUnavailable.value = scoreLogs == null;
      _page = 0;
      _rebuild();
      hasMore.value = billsPage.hasMore;
      _loadedEpoch = epoch;
      _loadedAccountId = accountId;
      initialError.value = null;
    } catch (_) {
      if (!_stale(generation, epoch, accountId)) {
        if (records.isEmpty) {
          initialError.value = '用水记录获取失败，请重试';
        } else {
          refreshError.value = '刷新失败，已保留现有记录';
        }
      }
    } finally {
      isRefreshing.value = false;
    }
  }

  /// 加载下一页；失败保留已有记录，可再次调用重试。
  Future<void> loadMore() async {
    if (isLoading.value || isLoadingMore.value || !hasMore.value) return;
    if (_missingDeviceToken) return;
    final epoch = _epoch;
    final accountId = _accountId;
    if (_resetIfSessionChanged(epoch, accountId)) return;
    final generation = ++_generation;

    isLoadingMore.value = true;
    loadMoreError.value = null;
    try {
      final billsPage = await _fetchBills(page: _page + 1);
      if (_stale(generation, epoch, accountId)) return;
      if (billsPage == null) {
        loadMoreError.value = '加载更多失败，请重试';
        return;
      }

      _page += 1;
      for (final entry in parseWaterBillPage(billsPage.records)) {
        _bills.putIfAbsent(entry.billId, () => entry);
      }
      _rebuild();
      hasMore.value = billsPage.hasMore;
    } catch (_) {
      if (!_stale(generation, epoch, accountId)) {
        loadMoreError.value = '加载更多失败，请重试';
      }
    } finally {
      isLoadingMore.value = false;
    }
  }

  bool _stale(int generation, int epoch, String? accountId) =>
      generation != _generation || _sessionChanged(epoch, accountId);

  void _replaceBills(List<Map<String, dynamic>> rawRecords) {
    _bills
      ..clear()
      ..addEntries(
        parseWaterBillPage(
          rawRecords,
        ).map((entry) => MapEntry(entry.billId, entry)),
      );
  }

  void _rebuild() {
    final entries =
        _bills.values.toList()
          ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    records.assignAll(mergeWaterUsageRecords(entries, _scoreSpends));
    summary.value = summarizeWaterUsage(
      records,
      _clock(),
      estimate: estimate.value,
    );
  }

  void _clearData() {
    _bills.clear();
    _scoreSpends = const <String, int>{};
    _page = 0;
    _loadedEpoch = null;
    _loadedAccountId = null;
    records.clear();
    summary.value = null;
    hasMore.value = false;
    scoreUnavailable.value = false;
    deviceLoginRequired.value = false;
    initialError.value = null;
    loadMoreError.value = null;
    refreshError.value = null;
  }
}
