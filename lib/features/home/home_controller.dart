import 'dart:async';

import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_controller.dart';
import '../../core/app_info.dart';
import '../../core/models/account.dart';
import '../../core/models/device_model.dart';
import '../../core/models/settlement_bill.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../../core/services/account_service.dart';
import '../../core/services/diagnostic_log.dart';
import '../../core/services/drink_api_service.dart';
import '../../core/services/water_estimate_store.dart';
import '../../core/utils/account_display.dart';
import '../../core/utils/account_prefs_keys.dart';
import '../../core/utils/device_order.dart';
import '../scanner/scanner_page.dart';
import 'device_failure_dialog.dart';
import 'home_prompt_colors.dart';

/// 失败提示的呈现内容。
class DrinkFailurePrompt {
  const DrinkFailurePrompt({
    required this.title,
    required this.message,
    required this.isSessionExpired,
    this.isKnownActionable = false,
  });

  final String title;
  final String message;

  /// 是否为登录态过期。用于选择提示配色。
  final bool isSessionExpired;

  /// 是否为已知、用户可自行处理的业务拒绝（欠费、需支付、签约等）。
  /// 这类提示继续用 snackbar；其余设备失败弹出带诊断信息的对话框。
  final bool isKnownActionable;
}

/// 钱包支付被拒时按服务端返回码给出可操作的提示。
///
/// 结算级联由服务端执行（积分 → 钱包 → 支付宝），客户端不切换支付方式，
/// 因此这些拒绝都必须落到明确的用户动作上：充值或完成签约。
const _paymentRejectionPrompts = <int, String>{
  -52: '账户欠费，请充值后再使用',
  -82: '本次接水需要支付，请确认账户余额或完成支付',
  -88: '未签约支付宝代扣协议，请先在服务端完成签约后再使用',
  -87: '代扣签约已过期，请重新签约后再使用',
};

/// 把服务端返回转换为用户可读的失败提示。
///
/// 登录态过期（code -99）单独引导重新登录；设备登录被拒（code -21）
/// 解释原因并给出检查 Token / 重新登录的指引；钱包支付被拒的已知码
/// （-52/-82/-88/-87）给出可操作提示；其他业务错误透出服务端信息；
/// 都没有时退回 [fallback]。
DrinkFailurePrompt drinkFailurePrompt(
  DrinkResult result, {
  required String fallback,
}) {
  if (result.isSessionExpired) {
    return const DrinkFailurePrompt(
      title: '登录已过期',
      message: '请重新登录后再试',
      isSessionExpired: true,
    );
  }

  // 服务端文案是“扫码或应用市场下载慧生活798APP”，容易被误解成第三方
  // 客户端不能用；真实语义是设备登录信息未被接受。
  if (result.code == -21) {
    return const DrinkFailurePrompt(
      title: '设备登录未被接受',
      message:
          '当前账号的登录信息不能用于设备控制。'
          '请检查导入的 Token 是否填反，或在官方 App 重新登录后重新导入设备 Token；'
          '也可以改用短信登录。',
      isSessionExpired: false,
    );
  }

  final rejection =
      result.code == null ? null : _paymentRejectionPrompts[result.code];
  if (rejection != null) {
    return DrinkFailurePrompt(
      title: '失败',
      message: rejection,
      isSessionExpired: false,
      isKnownActionable: true,
    );
  }

  return DrinkFailurePrompt(
    title: '失败',
    message: result.message ?? fallback,
    isSessionExpired: false,
  );
}

/// 主页控制器
class HomeController extends GetxController {
  static const _lastSelectedDeviceIdKey = 'last_selected_device_id';
  static const _defaultDeviceIdKey = 'default_device_id';

  /// [apiService] 仅供测试注入替身；生产代码保持省略，沿用同一份单例。
  HomeController({
    DrinkApiService? apiService,
    AccountService? accountService,
    DiagnosticLog? diagnosticLog,
    Future<bool> Function(String key)? removePreference,
    Future<bool> Function(String key, String value)? setPreference,
    DateTime Function()? clock,
    WaterEstimateStore? estimateStore,
  }) : _apiService = apiService ?? DrinkApiService(),
       _accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : null),
       _diagnostics = diagnosticLog ?? DiagnosticLog(),
       _removePreference = removePreference,
       _setPreference = setPreference,
       _clock = clock ?? DateTime.now,
       _estimateStore = estimateStore ?? WaterEstimateStore();

  final DrinkApiService _apiService;
  final AccountService? _accountService;
  final DiagnosticLog _diagnostics;
  final Future<bool> Function(String key)? _removePreference;
  final Future<bool> Function(String key, String value)? _setPreference;
  final DateTime Function() _clock;
  final WaterEstimateStore _estimateStore;
  SharedPreferences? _prefs;
  Future<void> _preferenceWriteChain = Future<void>.value();

  AccountPrefsKeys get _keys =>
      AccountPrefsKeys(_accountService?.currentAccountId);

  String _storageKey(String key) => _keys.key(key);

  bool _closed = false;

  int get _sessionEpoch => _accountService?.sessionEpoch ?? 0;

  String? get _sessionAccountId => _accountService?.currentAccountId;

  /// 首页账号入口显示的当前账号；没有账号服务时保持为空。
  Account? get currentAccount => _accountService?.current;

  bool _sessionChanged(int epoch, String? accountId) =>
      _closed ||
      (_accountService?.sessionEpoch ?? 0) != epoch ||
      _accountService?.currentAccountId != accountId;

  Future<void> _queuePreferenceWrite(
    Future<bool> Function(SharedPreferences prefs) mutation,
  ) {
    final next = _preferenceWriteChain.catchError((_) {}).then((_) async {
      if (_prefs == null) {
        await _initPrefs();
      }
      await mutation(_prefs!);
    });
    _preferenceWriteChain = next;
    return next;
  }

  Future<bool> _removeSavedPreference(String key) async {
    var result = false;
    final storageKey = _storageKey(key);
    await _queuePreferenceWrite((prefs) async {
      result =
          _removePreference != null
              ? await _removePreference(storageKey)
              : await prefs.remove(storageKey);
      return result;
    });
    return result;
  }

  Future<bool> _setSavedPreference(String key, String value) async {
    var result = false;
    final storageKey = _storageKey(key);
    await _queuePreferenceWrite((prefs) async {
      result =
          _setPreference != null
              ? await _setPreference(storageKey, value)
              : await prefs.setString(storageKey, value);
      return result;
    });
    return result;
  }

  String? _logicalPreferenceValue(String key) {
    if (key == _defaultDeviceIdKey && _pendingDefaultMutation) {
      return _pendingDefaultDeviceId;
    }
    if (key == _defaultDeviceIdKey) {
      return defaultDeviceId.value ?? _prefs?.getString(_storageKey(key));
    }
    return _latestSelectedDeviceId ??
        _pendingSelectedDeviceId ??
        _prefs?.getString(_storageKey(key));
  }

  Future<bool> _removeSavedPreferenceIfCurrent(
    String key,
    String deviceId,
  ) async {
    var result = false;
    final storageKey = _storageKey(key);
    await _queuePreferenceWrite((prefs) async {
      final wasCurrent = _logicalPreferenceValue(key) == deviceId;
      final selectionVersion = _selectionVersion;
      final defaultVersion = _defaultVersion;
      if (!wasCurrent) return false;
      result =
          _removePreference != null
              ? await _removePreference(storageKey)
              : await prefs.remove(storageKey);
      if (!result) return false;
      if (key == _defaultDeviceIdKey &&
          _defaultVersion == defaultVersion &&
          defaultDeviceId.value == deviceId) {
        _defaultVersion++;
        defaultDeviceId.value = null;
      } else if (key == _lastSelectedDeviceIdKey &&
          _selectionVersion == selectionVersion &&
          (_latestSelectedDeviceId == deviceId ||
              _pendingSelectedDeviceId == deviceId)) {
        _latestSelectedDeviceId = null;
        _pendingSelectedDeviceId = null;
      }
      return result;
    });
    return result;
  }

  // 设备列表
  final RxList<DeviceModel> deviceList = <DeviceModel>[].obs;

  // 当前选中的设备索引
  final RxInt selectedDeviceIndex = (-1).obs;

  // 当前显式默认设备 ID
  final RxnString defaultDeviceId = RxnString();

  /// Device list layout: 'list' (compact single column) or 'grid' (two columns)
  final RxString layoutMode = 'list'.obs;

  /// Whether the home list is in drag-reorder mode
  final RxBool isReordering = false.obs;

  // 状态
  final RxBool isLoading = false.obs;
  final RxBool isDrinking = false.obs;

  /// 账户余额。null 表示未知/隐藏：未登录、接口失败或还没加载到。
  final RxnDouble walletBalance = RxnDouble();
  final RxnInt scoreBalance = RxnInt();

  /// 余额区是否展示：登录后才展示（失败时以占位符呈现，不弹错误）。
  final RxBool balanceVisible = false.obs;

  /// 首页“今日用水”卡的数据与状态。
  ///
  /// 登录后展示入口；数据未加载成功时以占位符呈现，不把失败当成
  /// “今日 0 元”。汇总只覆盖已加载的记录，完整数据在历史页。
  final Rxn<WaterUsageSummary> usageSummary = Rxn<WaterUsageSummary>();
  final RxBool usageSummaryVisible = false.obs;
  final RxBool usageScoreUnavailable = false.obs;
  final Rx<WaterEstimate> waterEstimate = const WaterEstimate().obs;
  List<WaterUsageRecord> _usageRecords = const <WaterUsageRecord>[];
  bool _estimateLoading = false;
  bool _usageInFlight = false;

  /// 本次接水的开始时刻。结算账单必须不早于它，避免把别人的账单算进来。
  /// 非本人发起的会话（预检发现占用）为 null，不做结算上报。
  DateTime? _sessionStartedAt;

  /// 结束接水成功后，设备端可能还会短暂返回“运行中”。在观察到空闲前
  /// 不把首页翻回接水态，避免结算刚完成又显示正在接水。
  bool _awaitingIdleAfterStop = false;

  /// 结算上报轮询。出账有延迟：有界轮询账单列表，命中后拉详情拿积分抵扣。
  Timer? _reportTimer;

  /// 上报轮询的并发挡板与次数上限。
  bool _reporting = false;
  static const int _maxReportAttempts = 5;

  /// 设备列表请求是否在途。普通字段而不是 Rx：它不驱动界面，
  /// 只用来挡住连点刷新造成的并发请求（后到的结果会覆盖前一条列表）。
  bool _loadInFlight = false;

  /// 当前设备列表请求的完成信号，供下拉刷新等待在途请求落地。
  Completer<void>? _deviceLoadSettled;

  /// 最近一轮设备列表请求是否失败；下拉刷新据此决定是否补拉一次。
  bool _lastDeviceLoadFailed = false;

  /// 在途期间又有人要求重载。不能直接丢掉：扫码添加后就是靠这一次重载
  /// 把新设备列出来。当前请求返回后补跑一次。
  bool _reloadQueued = false;

  /// 排队重载里是否包含可见请求。只要有一次普通加载排队，补跑就必须
  /// 保持可见（loading 与失败提示），不能被静默下拉吞掉。
  bool _reloadQueuedVisible = false;

  /// 下拉刷新正在进行。连拉只复用同一轮，避免并发请求互相覆盖。
  Future<void>? _refreshInFlight;

  /// 最近一次用户选择但尚未完成本地持久化的设备 ID。
  ///
  /// 刷新解析期间优先使用它，避免异步存储写入完成前读到旧的最近选择。
  String? _pendingSelectedDeviceId;
  String? _latestSelectedDeviceId;
  String? _selectionBeforeLoadId;
  bool _pendingDefaultMutation = false;
  String? _pendingDefaultDeviceId;
  int _defaultMutationToken = 0;
  final Set<String> _removedDeviceIds = <String>{};
  int _selectionVersion = 0;
  int _defaultVersion = 0;

  /// 在途的开始请求标记。预检加两次支付尝试让单次开始变成最多三个请求，
  /// 不挡住连点的话会把队列打爆。
  bool _starting = false;

  // 定时器
  Timer? _statusTimer;

  @override
  void onInit() {
    super.onInit();
    _initPrefs();
    loadDevices();
  }

  /// 初始化 SharedPreferences
  Future<void> _initPrefs() async {
    _prefs = await SharedPreferences.getInstance();
    final savedLayout = _prefs?.getString(_keys.key('device_list_layout'));
    if (savedLayout == 'list' || savedLayout == 'grid') {
      layoutMode.value = savedLayout!;
    }
  }

  @override
  void onClose() {
    _closed = true;
    _statusTimer?.cancel();
    _reportTimer?.cancel();
    super.onClose();
  }

  /// 拉取钱包与积分余额。
  ///
  /// 未登录时隐藏余额区；已登录但接口失败时保留已展示的旧值（首次
  /// 加载时旧值本为 null，即占位符），都不弹错误打断用户。
  ///
  /// 有账号服务时按账号实际 Token 选择通道：钱包只用 `appToken`，积分
  /// 主 Token 优先、缺失时回退 `appToken`。没有账号服务时沿用旧行为。
  Future<void> _loadBalances() async {
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    try {
      final loggedIn = await _apiService.isLoggedIn();
      if (_sessionChanged(epoch, accountId)) return;
      if (!loggedIn) {
        balanceVisible.value = false;
        walletBalance.value = null;
        scoreBalance.value = null;
        return;
      }
      balanceVisible.value = true;
      final account = _accountService?.current;
      final balance =
          account == null
              ? await _apiService.accountBalance()
              : await _apiService.accountBalance(
                mainToken: account.token,
                appToken: account.appToken,
              );
      if (_sessionChanged(epoch, accountId) || balance == null) return;
      walletBalance.value = balance.walletYuan;
      scoreBalance.value = balance.score;
    } catch (_) {
      // 刷新失败保留旧值，不清成占位符。
    }
  }

  /// 刷新首页余额；从钱包页、记录页返回时调用。
  Future<void> refreshBalances() => _loadBalances();

  /// 拉取首页“今日用水”卡需要的首屏汇总。
  ///
  /// 只使用第一页账单（每页 20 条）计算今日/本月/本年，完整汇总由历史页
  /// 随分页更新。请求失败时保留上一次成功值；首次失败时汇总为 null，
  /// 卡片以占位符呈现。
  Future<void> _loadUsageSummary() async {
    if (_usageInFlight || _closed) return;
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    _usageInFlight = true;
    try {
      final loggedIn = await _apiService.isLoggedIn();
      if (_sessionChanged(epoch, accountId)) return;
      if (!loggedIn) {
        usageSummaryVisible.value = false;
        usageSummary.value = null;
        usageScoreUnavailable.value = false;
        _usageRecords = const <WaterUsageRecord>[];
        return;
      }
      usageSummaryVisible.value = true;

      // 预估水量设置是全局偏好，可能在历史页刚修改过；异步读取并在
      // 完成后按新比例重算，不阻塞账单请求。
      unawaited(_refreshEstimate());
      if (_sessionChanged(epoch, accountId)) return;

      final account = _accountService?.current;
      // 有账号但没有设备 Token 时，账单无法查询：保持占位，不发请求。
      if (account != null && account.appToken.isEmpty) {
        usageSummary.value = null;
        usageScoreUnavailable.value = false;
        _usageRecords = const <WaterUsageRecord>[];
        return;
      }

      final billsFuture =
          account == null
              ? _apiService.billListPage()
              : _apiService.billListPage(
                token: account.appToken,
                appToken: true,
              );
      final scoresFuture =
          account == null
              ? _apiService.scoreLogList()
              : (account.token.isNotEmpty
                  ? _apiService.scoreLogList(token: account.token)
                  : _apiService.scoreLogList(
                    token: account.appToken,
                    appToken: true,
                  ));
      final billsPage = await billsFuture;
      final scoreLogs = await scoresFuture;
      if (_sessionChanged(epoch, accountId) || billsPage == null) return;

      final entries = parseWaterBillPage(billsPage.records);
      final scoreSpends =
          scoreLogs == null
              ? const <String, int>{}
              : scoreSpendByBillId(scoreLogs);
      _usageRecords = mergeWaterUsageRecords(entries, scoreSpends);
      usageSummary.value = summarizeWaterUsage(
        _usageRecords,
        _clock(),
        estimate: waterEstimate.value,
      );
      usageScoreUnavailable.value = scoreLogs == null;
    } catch (_) {
      // 失败保留旧值；首次失败时汇总为 null，卡片以占位符呈现。
    } finally {
      _usageInFlight = false;
    }
  }

  /// 首页卡返回后刷新今日用水；失败静默保留旧值。
  Future<void> refreshUsageSummary() => _loadUsageSummary();

  /// 异步读取全局预估水量设置，并在变化后按新比例重算。
  Future<void> _refreshEstimate() async {
    if (_estimateLoading) return;
    _estimateLoading = true;
    try {
      final next = await _estimateStore.load();
      if (next.visible == waterEstimate.value.visible &&
          next.amountYuan == waterEstimate.value.amountYuan &&
          next.volumeMl == waterEstimate.value.volumeMl) {
        return;
      }
      waterEstimate.value = next;
      if (_usageRecords.isNotEmpty) {
        usageSummary.value = summarizeWaterUsage(
          _usageRecords,
          _clock(),
          estimate: next,
        );
      }
    } catch (_) {
      // 读取失败保留当前设置。
    } finally {
      _estimateLoading = false;
    }
  }

  /// 加载设备列表。
  ///
  /// [silent] 用于下拉刷新：不切换全屏 loading，也不弹加载失败提示，
  /// 让已展示的内容留在原位等待新数据。
  Future<void> loadDevices({bool silent = false}) async {
    if (_loadInFlight) {
      _reloadQueued = true;
      if (!silent) _reloadQueuedVisible = true;
      return;
    }
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    _loadInFlight = true;
    final settled = Completer<void>();
    _deviceLoadSettled = settled;
    var failed = false;
    if (!silent) isLoading.value = true;
    try {
      _selectionBeforeLoadId = currentDevice?.id;
      final devices = await _apiService.getDeviceList();
      if (_sessionChanged(epoch, accountId)) {
        _clearReloadQueue();
        return;
      }

      // 检查是否登录失效
      if (devices.isNotEmpty && devices[0]["name"] == "登录已过期") {
        if (!silent) {
          Get.snackbar(
            '提示',
            '登录已过期，请在账号管理中重新检测或切换账号',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: HomePromptColors.warning,
            colorText: HomePromptColors.label,
          );
        }
        // 账号失效不跳登录页：保留首页，账号管理入口才能继续操作。
        _clearReloadQueue();
        return;
      }

      deviceList.value =
          devices
              .map((e) => DeviceModel.fromJson(e))
              .where((device) => !_removedDeviceIds.contains(device.id))
              .toList();

      // 首屏让列表先渲染，余额与用水在后台补；下拉刷新由 refreshHome
      // 统一等待，设备列表失败也不会阻断余额、用水和状态刷新。
      if (!silent) {
        unawaited(_loadBalances());
        unawaited(_loadUsageSummary());
      }

      // 加载备注
      await _loadDeviceNotes();

      // 应用本地自定义顺序
      await _applySavedOrder();

      // 按显式默认、最近选择和当前排序后的第一台设备恢复选择。
      await _resolveSavedSelection();
    } catch (e) {
      failed = true;
      if (!_sessionChanged(epoch, accountId) && !silent) {
        _err('加载设备失败');
      }
    } finally {
      _loadInFlight = false;
      _lastDeviceLoadFailed = failed;
      if (identical(_deviceLoadSettled, settled)) {
        _deviceLoadSettled = null;
      }
      settled.complete();
      if (!_closed && !silent) isLoading.value = false;
    }
    // 登录过期那条分支已经在 try 里 return 了，不会走到这里补跑。
    if (_reloadQueued && !_sessionChanged(epoch, accountId)) {
      final queuedSilent = !_reloadQueuedVisible;
      _clearReloadQueue();
      return loadDevices(silent: queuedSilent);
    }
    _clearReloadQueue();
  }

  void _clearReloadQueue() {
    _reloadQueued = false;
    _reloadQueuedVisible = false;
  }

  /// 下拉刷新首页：设备列表、余额、积分、今日用水和当前设备运行状态。
  ///
  /// 刷新中再次触发复用同一轮；正在进行的设备列表请求不重复发起。
  /// 所有请求失败都静默保留旧值，与余额/用水的既有失败处理一致。
  Future<void> refreshHome() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    final future = _runHomeRefresh();
    _refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    });
  }

  Future<void> _runHomeRefresh() async {
    if (_closed) return;
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    if (_loadInFlight) {
      // 先等上一轮列表请求落地；成功后就是本次刷新的结果，失败才补拉。
      await _awaitDeviceLoad();
      if (!_loadInFlight && _lastDeviceLoadFailed) {
        await loadDevices(silent: true);
      }
    } else {
      await loadDevices(silent: true);
    }
    // 列表失败不影响余额、积分和用水各自刷新；它们各自保留旧值。
    await Future.wait([_loadBalances(), _loadUsageSummary()]);
    if (_closed || _sessionChanged(epoch, accountId)) return;
    await _syncCurrentDeviceStatus();
  }

  /// 等在途设备列表请求（含排队补跑）全部落地。
  Future<void> _awaitDeviceLoad() async {
    while (_loadInFlight) {
      final settled = _deviceLoadSettled;
      if (settled == null) return;
      await settled.future;
    }
  }

  /// 按当前设备状态同步首页的接水显示。
  ///
  /// 空闲才算“已停止用水”；离线、禁用、未知或查询失败都保持原状。
  /// 正在接水时读到空闲会短暂复检一次，避免启动瞬间的旧状态误结算。
  Future<void> _syncCurrentDeviceStatus() async {
    try {
      await _syncCurrentDeviceStatusUnsafe();
    } catch (_) {
      // 状态查询失败保留下拉前的接水显示，不打断页面。
    }
  }

  Future<void> _syncCurrentDeviceStatusUnsafe() async {
    if (_starting) return;
    final device = currentDevice;
    if (device == null) return;
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;

    final result = await _apiService.deviceStatus(deviceId: device.id);
    if (_closed ||
        _sessionChanged(epoch, accountId) ||
        currentDevice?.id != device.id) {
      return;
    }
    if (!result.success || result.status == null) return;
    final status = result.status!;

    if (status.isAvailable) {
      _awaitingIdleAfterStop = false;
      if (!isDrinking.value) return;
      final sessionStartedAt = _sessionStartedAt;
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (_closed ||
          _starting ||
          !isDrinking.value ||
          _sessionStartedAt != sessionStartedAt ||
          _sessionChanged(epoch, accountId) ||
          currentDevice?.id != device.id) {
        return;
      }
      final recheck = await _apiService.deviceStatus(deviceId: device.id);
      if (_closed || _sessionChanged(epoch, accountId)) return;
      if (!recheck.success ||
          recheck.status == null ||
          !recheck.status!.isAvailable) {
        return;
      }
      isDrinking.value = false;
      _statusTimer?.cancel();
      _statusTimer = null;
      _startSettlementReport(device.id);
      return;
    }

    if (status.isRunning) {
      // 刚结束接水时设备可能还没切到空闲，先保持结算后的“准备就绪”。
      if (_awaitingIdleAfterStop) return;
      if (!isDrinking.value) {
        isDrinking.value = true;
        _startStatusCheck();
      } else if (_statusTimer == null) {
        // 轮询已到 30 分钟上限或被设备切换打断时，刷新把它接回来。
        _startStatusCheck();
      }
    }
  }

  /// 加载设备备注
  Future<void> _loadDeviceNotes() async {
    if (_prefs == null) {
      await _initPrefs();
    }

    for (var device in deviceList) {
      final note = _prefs?.getString(_keys.note(device.id));
      if (note != null && note.isNotEmpty) {
        device.note = note;
      }
    }
  }

  /// 保存设备备注
  Future<void> saveDeviceNote(String deviceId, String note) async {
    if (_prefs == null) {
      await _initPrefs();
    }

    await _prefs?.setString(_keys.note(deviceId), note);

    // 更新设备列表中的备注
    final index = deviceList.indexWhere((d) => d.id == deviceId);
    if (index != -1) {
      deviceList[index].note = note;
      deviceList.refresh();
    }
  }

  /// 按本地 order 重排设备列表
  Future<void> _applySavedOrder() async {
    if (_prefs == null) {
      await _initPrefs();
    }
    final order =
        _prefs?.getStringList(_keys.key('device_order')) ?? <String>[];
    final selectedId = currentDevice?.id;
    deviceList.value =
        order.isEmpty
            ? deviceList.toList()
            : applyDeviceOrder(deviceList.toList(), order);

    if (selectedId != null) {
      final newIndex = deviceList.indexWhere((d) => d.id == selectedId);
      selectedDeviceIndex.value =
          newIndex >= 0 ? newIndex : (deviceList.isEmpty ? -1 : 0);
    }
  }

  /// 按已加载设备的稳定 ID 恢复当前选择，并清理已确认失效的偏好。
  Future<void> _resolveSavedSelection() async {
    if (_prefs == null) {
      await _initPrefs();
    }
    if (deviceList.isEmpty) {
      selectedDeviceIndex.value = -1;
      return;
    }

    final selectionVersion = _selectionVersion;
    final defaultVersion = _defaultVersion;
    final defaultId =
        _pendingDefaultMutation
            ? _pendingDefaultDeviceId
            : _prefs?.getString(_storageKey(_defaultDeviceIdKey));
    defaultDeviceId.value = defaultId;
    final lastSelectedId =
        _latestSelectedDeviceId ??
        _pendingSelectedDeviceId ??
        _prefs?.getString(_storageKey(_lastSelectedDeviceIdKey));
    final defaultIndex =
        isDrinking.value
            ? -1
            : defaultId == null || _removedDeviceIds.contains(defaultId)
            ? -1
            : deviceList.indexWhere((device) => device.id == defaultId);
    final lastSelectedIndex =
        lastSelectedId == null || _removedDeviceIds.contains(lastSelectedId)
            ? -1
            : deviceList.indexWhere((device) => device.id == lastSelectedId);
    final currentIndex =
        _selectionBeforeLoadId == null
            ? -1
            : deviceList.indexWhere(
              (device) => device.id == _selectionBeforeLoadId,
            );

    if (!isDrinking.value && defaultId != null && defaultIndex < 0) {
      await _removeSavedPreferenceIfCurrent(_defaultDeviceIdKey, defaultId);
    }
    if (lastSelectedId != null && lastSelectedIndex < 0) {
      await _removeSavedPreferenceIfCurrent(
        _lastSelectedDeviceIdKey,
        lastSelectedId,
      );
    }

    if (_defaultVersion != defaultVersion || _pendingDefaultMutation) {
      await _preferenceWriteChain;
      if (_defaultVersion != defaultVersion || _pendingDefaultMutation) {
        await _resolveSavedSelection();
      }
      return;
    }

    if (_selectionVersion != selectionVersion) {
      final latestId = _latestSelectedDeviceId;
      final latestIndex =
          latestId == null
              ? -1
              : deviceList.indexWhere((device) => device.id == latestId);
      if (latestId != null &&
          latestIndex >= 0 &&
          !_removedDeviceIds.contains(latestId)) {
        final persistedSelectionVersion = _selectionVersion;
        await _setSavedPreference(_lastSelectedDeviceIdKey, latestId);
        if (_selectionVersion == persistedSelectionVersion) {
          selectedDeviceIndex.value = latestIndex;
          return;
        }

        final newestId = _latestSelectedDeviceId;
        final newestIndex =
            newestId == null
                ? -1
                : deviceList.indexWhere((device) => device.id == newestId);
        if (newestId != null &&
            newestIndex >= 0 &&
            !_removedDeviceIds.contains(newestId)) {
          selectedDeviceIndex.value = newestIndex;
          return;
        }
        return _resolveSavedSelection();
      }
      _latestSelectedDeviceId = null;
      _pendingSelectedDeviceId = null;
    }

    selectedDeviceIndex.value =
        isDrinking.value && currentIndex >= 0
            ? currentIndex
            : defaultIndex >= 0
            ? defaultIndex
            : lastSelectedIndex >= 0
            ? lastSelectedIndex
            : currentIndex >= 0
            ? currentIndex
            : 0;
  }

  /// 将当前设备顺序写入本地
  Future<void> _saveDeviceOrder() async {
    if (_prefs == null) {
      await _initPrefs();
    }
    final ids = deviceList.map((d) => d.id).toList();
    await _prefs?.setStringList(_keys.key('device_order'), ids);
  }

  /// 切换列表布局：'list' | 'grid'
  Future<void> setLayoutMode(String mode) async {
    if (mode != 'list' && mode != 'grid') return;
    if (layoutMode.value == mode) return;
    layoutMode.value = mode;
    if (_prefs == null) {
      await _initPrefs();
    }
    await _prefs?.setString(_keys.key('device_list_layout'), mode);
  }

  /// 进入 / 退出拖拽排序模式
  void toggleReorderMode() {
    if (isDrinking.value) {
      Get.snackbar(
        '提示',
        '正在接水中，请先结算',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: HomePromptColors.notice,
        colorText: HomePromptColors.label,
      );
      return;
    }
    if (deviceList.isEmpty) return;
    isReordering.value = !isReordering.value;
  }

  /// 拖拽重排（ReorderableListView 回调）
  void reorderDevices(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= deviceList.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= deviceList.length) return;

    final selectedId = currentDevice?.id;
    final item = deviceList.removeAt(oldIndex);
    deviceList.insert(target, item);

    if (selectedId != null) {
      selectedDeviceIndex.value = deviceList.indexWhere(
        (d) => d.id == selectedId,
      );
    }

    _saveDeviceOrder();
  }

  /// 获取当前选中的设备
  DeviceModel? get currentDevice {
    if (selectedDeviceIndex.value >= 0 &&
        selectedDeviceIndex.value < deviceList.length) {
      return deviceList[selectedDeviceIndex.value];
    }
    return null;
  }

  /// 选择设备
  Future<void> selectDevice(int index) async {
    if (isDrinking.value) {
      Get.snackbar(
        '提示',
        '正在接水中，请先结算',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: HomePromptColors.notice,
        colorText: HomePromptColors.label,
      );
      return;
    }
    if (index < 0 || index >= deviceList.length) return;
    if (_prefs == null) {
      await _initPrefs();
    }
    final deviceId = deviceList[index].id;
    final previousId = _latestSelectedDeviceId ??
        _prefs?.getString(_storageKey(_lastSelectedDeviceIdKey));
    final previousIndex = selectedDeviceIndex.value;
    final version = ++_selectionVersion;
    _latestSelectedDeviceId = deviceId;
    _pendingSelectedDeviceId = deviceId;
    selectedDeviceIndex.value = index;
    try {
      final saved = await _saveLastSelectedDeviceId(deviceId);
      if (!saved && _selectionVersion == version) {
        _latestSelectedDeviceId = previousId;
        _pendingSelectedDeviceId = null;
        selectedDeviceIndex.value = previousIndex;
      }
    } catch (_) {
      if (_selectionVersion == version) {
        _latestSelectedDeviceId = previousId;
        _pendingSelectedDeviceId = null;
        selectedDeviceIndex.value = previousIndex;
      }
    } finally {
      if (_selectionVersion == version) {
        _pendingSelectedDeviceId = null;
      }
    }
  }

  /// 保存最近一次选择的设备 ID。
  Future<bool> _saveLastSelectedDeviceId(String deviceId) async {
    if (_prefs == null) {
      await _initPrefs();
    }
    return _setSavedPreference(_lastSelectedDeviceIdKey, deviceId);
  }

  /// 将设备设为本地默认，并立即选中它。
  Future<void> setDefaultDevice(DeviceModel device) async {
    if (isDrinking.value ||
        _removedDeviceIds.contains(device.id) ||
        !deviceList.any((item) => item.id == device.id)) {
      return;
    }
    final previousDefaultId = defaultDeviceId.value;
    final previousSelectedIndex = selectedDeviceIndex.value;
    _defaultVersion++;
    _selectionVersion++;
    final mutationToken = ++_defaultMutationToken;
    _pendingDefaultMutation = true;
    _pendingDefaultDeviceId = device.id;
    defaultDeviceId.value = device.id;
    final index = deviceList.indexWhere((item) => item.id == device.id);
    if (index >= 0) {
      selectedDeviceIndex.value = index;
    }
    deviceList.refresh();
    try {
      final saved = await _setSavedPreference(_defaultDeviceIdKey, device.id);
      if (!saved && _defaultMutationToken == mutationToken) {
        defaultDeviceId.value = previousDefaultId;
        selectedDeviceIndex.value = previousSelectedIndex;
      }
    } catch (_) {
      if (_defaultMutationToken == mutationToken) {
        defaultDeviceId.value = previousDefaultId;
        selectedDeviceIndex.value = previousSelectedIndex;
      }
    } finally {
      if (_defaultMutationToken == mutationToken) {
        _pendingDefaultMutation = false;
        _pendingDefaultDeviceId = null;
      }
    }
  }

  /// 取消本地默认设备，立即恢复最近一次选择。
  Future<void> clearDefaultDevice() async {
    if (isDrinking.value) return;
    if (_prefs == null) {
      await _initPrefs();
    }
    final previousDefaultId = defaultDeviceId.value;
    final previousSelectedIndex = selectedDeviceIndex.value;
    _defaultVersion++;
    _selectionVersion++;
    final mutationToken = ++_defaultMutationToken;
    _pendingDefaultMutation = true;
    _pendingDefaultDeviceId = null;
    defaultDeviceId.value = null;
    final lastSelectedId =
        _latestSelectedDeviceId ?? _prefs?.getString(_storageKey(_lastSelectedDeviceIdKey));
    final index =
        lastSelectedId == null
            ? -1
            : deviceList.indexWhere((item) => item.id == lastSelectedId);
    if (index >= 0) {
      selectedDeviceIndex.value = index;
    }
    deviceList.refresh();
    try {
      final removed = await _removeSavedPreference(_defaultDeviceIdKey);
      if (!removed && _defaultMutationToken == mutationToken) {
        defaultDeviceId.value = previousDefaultId;
        selectedDeviceIndex.value = previousSelectedIndex;
      }
    } catch (_) {
      if (_defaultMutationToken == mutationToken) {
        defaultDeviceId.value = previousDefaultId;
        selectedDeviceIndex.value = previousSelectedIndex;
      }
    } finally {
      if (_defaultMutationToken == mutationToken) {
        _pendingDefaultMutation = false;
      }
    }
  }

  /// 开始接水
  ///
  /// 先查设备状态做预检：离线、禁用直接拦截，设备被他人使用中则同步为
  /// 可结算态而不重发开始请求。开始请求只发钱包支付（ptype=91），结算
  /// 级联（积分 → 钱包 → 支付宝）由服务端执行，被拒按错误码如实提示，
  /// 不存在支付方式回退；登录态过期不重试。
  Future<void> startDrinking() async {
    if (currentDevice == null) {
      Get.snackbar(
        '提示',
        '请先选择设备',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: HomePromptColors.notice,
        colorText: HomePromptColors.label,
      );
      return;
    }
    if (_starting) return;
    _starting = true;
    try {
      final deviceId = currentDevice!.id;

      // 预检：状态接口本身失败时不拦截（保留旧行为，让开始请求自己暴露错误）。
      final precheck = await _apiService.deviceStatus(deviceId: deviceId);
      if (precheck.success && precheck.status != null) {
        final status = precheck.status!;
        if (status.isOffline) {
          _err('设备离线，请稍后再试');
          return;
        }
        if (status.isDisabled) {
          _err('设备已被禁用，请联系管理员');
          return;
        }
        if (!status.isAvailable) {
          // 设备正在运行：同步为可结算状态，避免重复发起启动。
          _awaitingIdleAfterStop = false;
          isDrinking.value = true;
          _startStatusCheck();
          _notice('设备正在使用中，可点击结算结束本次使用');
          return;
        }
      }

      // 服务端结算级联（积分 → 钱包 → 支付宝）只有在账户级积分抵扣开关
      // useScore 开启时才扣积分；官方 App 在设备支付页提供「开启自动抵扣」，
      // 参考客户端在每次启动设备前同步该开关。这里同样先同步再启动；
      // 同步失败则中止本次启动——绝不在开关未开时静默扣款。不自动重试。
      final switchSync = await _apiService.setUseScore();
      if (!switchSync.success) {
        // 专用提示，与启动被拒的码位提示分开：明确本次没有开始接水，
        // 服务端原因非空时附在括号里。
        final reason = switchSync.message;
        _err(
          reason == null || reason.isEmpty
              ? '积分抵扣开关同步失败，本次未开始接水'
              : '积分抵扣开关同步失败（$reason），本次未开始接水',
        );
        return;
      }

      // ptype=91（钱包支付）是唯一的开始请求类型：结算级联（积分 → 钱包
      // → 支付宝）由服务端执行，被拒时按错误码如实提示，不存在回退。
      final startedAt = DateTime.now();
      final result = await _apiService.startDrinking(
        deviceId: deviceId,
        ptype: DrinkApiService.walletPaymentType,
      );

      if (result.success) {
        _awaitingIdleAfterStop = false;
        isDrinking.value = true;
        _sessionStartedAt = startedAt;
        _startStatusCheck();
        _ok('开始接水');
        return;
      }

      // 服务端 -21 表示设备登录信息未被接受。导入的 qlife 账号可能把设备
      // Token 放在了 appToken 槽位；只有在重新探测确认它与主 Token 属于
      // 同一账号时，才用它对本次 dev/start 重试一次，避免用错账号启动。
      final account = _accountService?.current;
      final attempts = <DiagnosticAttempt>[
        _attempt('main', result, account?.token ?? _apiService.activeToken),
      ];
      var finalResult = result;
      var appTokenIdentity = account?.appToken.isNotEmpty == true
          ? 'not-checked'
          : 'absent';
      var fallbackOutcome = 'not-attempted';

      if (result.code == -21 &&
          account != null &&
          account.appToken.isNotEmpty &&
          account.appToken != account.token) {
        final probe = await _apiService.probeToken(account.appToken);
        appTokenIdentity = probe.valid
            ? (_sameAccount(account, probe) ? 'matched' : 'mismatched')
            : (probe.failure == TokenProbeFailure.rateLimited
                  ? 'unverifiable'
                  : 'invalid');
        if (appTokenIdentity == 'matched') {
          final retry = await _apiService.startDrinking(
            deviceId: deviceId,
            ptype: DrinkApiService.walletPaymentType,
            authToken: account.appToken,
          );
          attempts.add(_attempt('app', retry, account.appToken));
          fallbackOutcome = retry.success ? 'succeeded' : 'failed';
          finalResult = retry;
          if (retry.success) {
            _awaitingIdleAfterStop = false;
            isDrinking.value = true;
            _sessionStartedAt = startedAt;
            _startStatusCheck();
            _ok('开始接水');
            return;
          }
        }
      }

      await _fail(
        finalResult,
        fallback: '设备无响应，请检查设备状态',
        operation: 'start',
        endpoint: finalResult.endpoint ?? '/dev/start',
        deviceId: deviceId,
        attempts: attempts,
        appTokenIdentity: appTokenIdentity,
        fallbackOutcome: fallbackOutcome,
      );
    } catch (e) {
      _err('操作失败');
    } finally {
      _starting = false;
    }
  }

  /// 结束接水
  Future<void> stopDrinking() async {
    if (currentDevice == null) return;
    final deviceId = currentDevice!.id;

    try {
      final result = await _apiService.stopDrinking(deviceId: deviceId);

      _statusTimer?.cancel();
      isDrinking.value = false;

      if (result.success) {
        _awaitingIdleAfterStop = true;
        _ok('已结算');
        // 结算已完成：先刷新余额，再等出账后上报消费明细。
        unawaited(_loadBalances());
        unawaited(_loadUsageSummary());
        _startSettlementReport(deviceId);
      } else {
        await _fail(
          result,
          fallback: '结算可能未成功，请检查',
          operation: 'stop',
          endpoint: result.endpoint ?? '/dev/end',
          deviceId: deviceId,
          attempts: [
            _attempt(
              'main',
              result,
              _accountService?.current?.token ?? _apiService.activeToken,
            ),
          ],
        );
      }
    } catch (e) {
      isDrinking.value = false;
      _statusTimer?.cancel();
    }
  }

  /// 结算上报：有界轮询账单列表，命中本次会话的账单后拉详情报三段金额。
  ///
  /// 出账有延迟且积分抵扣只在详情里（列表不含 promo），所以是
  /// 列表 → 详情两步。窗口耗尽或详情始终拿不到时静默结束——积分全额
  /// 抵扣的账单在列表里 payment 为零，只报列表会把 ¥0 误当全额，宁可不报。
  void _startSettlementReport(String deviceId) {
    // 读取即清除：会话起点只服务一次上报。预检「接管」的会话没有自己的
    // 起点，不得复用上一次会话的起点把他人账单算进来。
    final since = _sessionStartedAt;
    _sessionStartedAt = null;
    if (since == null) return;
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    _reportTimer?.cancel();
    var attempts = 0;
    _reportTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (_reporting) return;
      _reporting = true;
      attempts++;
      try {
        final bills = await _apiService.billList();
        if (_sessionChanged(epoch, accountId)) {
          timer.cancel();
          _reportTimer = null;
          return;
        }
        final candidate = SettlementBillParser.latestFromList(
          bills,
          deviceId: deviceId,
          since: since,
        );
        if (candidate != null) {
          final bill = await _apiService.billDetail(billId: candidate.billId);
          if (_sessionChanged(epoch, accountId)) {
            timer.cancel();
            _reportTimer = null;
            return;
          }
          final consumption =
              bill == null
                  ? null
                  : SettlementBillParser.fromDetail(bill, deviceId: deviceId);
          if (consumption != null) {
            timer.cancel();
            _reportTimer = null;
            _notice(_consumptionPrompt(consumption));
            await _loadBalances();
            unawaited(_loadUsageSummary());
            return;
          }
        }
        if (attempts >= _maxReportAttempts) {
          timer.cancel();
          _reportTimer = null;
          await _loadBalances();
          unawaited(_loadUsageSummary());
        }
      } catch (_) {
        if (attempts >= _maxReportAttempts) {
          timer.cancel();
          _reportTimer = null;
        }
      } finally {
        _reporting = false;
      }
    });
  }

  /// 消费明细的提示文案：无费用、积分抵扣、钱包支付三种信息按需出现；
  /// 开启预估水量时附带按当前比例换算的估算水量。
  String _consumptionPrompt(SettlementConsumption consumption) {
    if (consumption.noCharge) return '本次未产生费用';
    final total = consumption.totalYuan.toStringAsFixed(2);
    final buffer = StringBuffer();
    if (consumption.scoreYuan <= 0) {
      buffer.write('本次消费 ¥$total');
    } else {
      final score = consumption.scoreYuan.toStringAsFixed(2);
      if (consumption.walletYuan <= 0) {
        buffer.write('本次消费 ¥$total（积分抵扣 ¥$score）');
      } else {
        final wallet = consumption.walletYuan.toStringAsFixed(2);
        buffer.write('本次消费 ¥$total（积分抵扣 ¥$score · 钱包支付 ¥$wallet）');
      }
    }

    final estimate = waterEstimate.value;
    final water = estimate.waterMillilitresForMilli(
      (consumption.totalYuan * 1000).round(),
    );
    if (estimate.visible && water > 0) {
      buffer.write(' · 水量约 ${formatEstimatedWater(water)}');
    }
    return buffer.toString();
  }

  /// 按服务端返回码呈现失败原因。
  ///
  /// 登录态过期和已知可操作的支付拒绝继续用 snackbar；其他设备失败弹出
  /// 带脱敏诊断信息的对话框，便于用户把实际原因反馈回来。
  Future<void> _fail(
    DrinkResult result, {
    required String fallback,
    required String operation,
    required String endpoint,
    required String deviceId,
    List<DiagnosticAttempt>? attempts,
    String appTokenIdentity = 'not-checked',
    String fallbackOutcome = 'not-attempted',
  }) async {
    final prompt = drinkFailurePrompt(result, fallback: fallback);
    if (prompt.isSessionExpired || prompt.isKnownActionable) {
      Get.snackbar(
        prompt.title,
        prompt.message,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: prompt.isSessionExpired
            ? HomePromptColors.warning
            : HomePromptColors.error,
        colorText: HomePromptColors.label,
      );
      return;
    }

    final account = _accountService?.current;
    final entry = DeviceFailureDiagnostic(
      time: _clock(),
      operation: operation,
      endpoint: endpoint,
      accountUidMasked: maskIdentifier(account?.uid ?? ''),
      accountEidMasked: maskIdentifier(account?.eid ?? ''),
      accountPhoneMasked: maskIdentifier(account?.phone ?? ''),
      deviceIdMasked: maskIdentifier(deviceId),
      appVersion: AppInfo.fullVersion,
      platform: AppInfo.platform,
      appTokenState: (account?.appToken.isNotEmpty ?? false)
          ? 'present'
          : 'absent',
      appTokenIdentity: appTokenIdentity,
      fallbackOutcome: fallbackOutcome,
      attempts:
          attempts ??
          [
            _attempt(
              'main',
              result,
              account?.token ?? _apiService.activeToken,
            ),
          ],
    );

    try {
      await _diagnostics.record(entry);
    } catch (_) {
      // 诊断写入失败不应掩盖原始业务错误或阻止用户看到提示。
    }

    await showDeviceFailureDialog(
      title: prompt.title,
      message: prompt.message,
      diagnosticText: entry.toText(),
    );
  }

  DiagnosticAttempt _attempt(
    String credential,
    DrinkResult result,
    String token,
  ) {
    return DiagnosticAttempt(
      credential: credential,
      tokenFingerprint: tokenFingerprint(token),
      httpStatus: result.httpStatus,
      code: result.code,
      message: _sanitizeMessage(result.message),
      transportError: _sanitizeMessage(result.transportError),
    );
  }

  /// Keeps copied diagnostics short and single-line.
  static String? _sanitizeMessage(String? value) {
    if (value == null) return null;
    final trimmed = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length <= 160
        ? trimmed
        : '${trimmed.substring(0, 160)}…';
  }

  /// uid 优先；uid 缺失时用手机号判断 appToken 是否属于当前账号。
  static bool _sameAccount(Account account, TokenProbeResult probe) {
    if (account.uid.isNotEmpty && probe.uid.isNotEmpty) {
      return account.uid == probe.uid;
    }
    final accountPhone = account.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final probePhone = probe.phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (accountPhone.isNotEmpty && probePhone.isNotEmpty) {
      return accountPhone == probePhone;
    }
    return false;
  }

  /// 开始状态检查
  ///
  /// 每秒轮询设备状态：机器端停止用水变空闲后尽快收起「接水中」。
  /// 启动后的前 2 次轮询（约 2 秒）忽略空闲读数，避免开始请求刚成功、
  /// 设备状态尚未切换时误收起；之后连续 2 次空闲才收起。
  /// 30 分钟上限防止异常情况下定时器长期驻留；轮询中登录过期则终止
  /// 轮询并引导重新登录，但不打断用户正在看的页面。
  void _startStatusCheck() {
    _statusTimer?.cancel();
    final deviceId = currentDevice?.id;
    if (deviceId == null) return;
    int idleCount = 0;
    int ticks = 0;
    const startupGraceTicks = 2;
    const idleConfirmations = 2;
    const maxPollTicks = 30 * 60;
    final epoch = _sessionEpoch;
    final accountId = _sessionAccountId;
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (currentDevice?.id != deviceId ||
          _sessionChanged(epoch, accountId)) {
        timer.cancel();
        if (identical(_statusTimer, timer)) _statusTimer = null;
        return;
      }
      ticks++;
      if (ticks > maxPollTicks) {
        timer.cancel();
        if (identical(_statusTimer, timer)) _statusTimer = null;
        return;
      }

      try {
        final result = await _apiService.deviceStatus(deviceId: deviceId);
        if (_closed ||
            currentDevice?.id != deviceId ||
            _sessionChanged(epoch, accountId)) {
          return;
        }
        if (!result.success || result.status == null) return;

        final isAvailable = result.status!.isAvailable;
        final withinStartupGrace = ticks <= startupGraceTicks;
        if (isAvailable && !withinStartupGrace) {
          idleCount++;
          if (idleCount >= idleConfirmations) {
            // 设备空闲，自动结算
            isDrinking.value = false;
            timer.cancel();
            if (identical(_statusTimer, timer)) _statusTimer = null;
            // 非本人发起的会话没有会话起点，不做结算上报（见 _startSettlementReport）。
            _startSettlementReport(deviceId);
          }
        } else if (!isAvailable) {
          idleCount = 0;
        }
      } catch (_) {
        // 单次轮询失败不打断：下一秒继续。
      }
    });
  }

  /// 扫码添加设备
  ///
  /// 二维码末段先经 `qr/use` 换取真实设备 ID（官方扫码入口走同一接口），
  /// 解析失败时回退二维码末段本身，尽量保持添加能力。
  Future<void> scanAndAddDevice() async {
    final result = await Get.to(() => const ScannerPage());

    if (result != null && result is String) {
      // 提取设备ID
      String deviceId = result;
      if (result.contains("/")) {
        deviceId = result.split("/").last;
      }

      try {
        final resolved = await _apiService.resolveQrDevice(qrId: deviceId);
        if (resolved.isNotEmpty) {
          deviceId = resolved;
        }

        final success = await _apiService.toggleFavoriteDevice(
          deviceId: deviceId,
          isRemove: false,
        );

        if (success) {
          _removedDeviceIds.remove(deviceId);
          _ok('设备添加成功');
          loadDevices();
        } else {
          Get.snackbar(
            '失败',
            '添加设备失败',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: HomePromptColors.error,
            colorText: HomePromptColors.label,
          );
        }
      } catch (e) {
        Get.snackbar(
          '错误',
          '添加设备时出错',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: HomePromptColors.error,
          colorText: HomePromptColors.label,
        );
      }
    }
  }

  /// 删除设备
  Future<void> removeDevice(DeviceModel device) async {
    if (isDrinking.value && currentDevice?.id == device.id) return;
    try {
      final success = await _apiService.toggleFavoriteDevice(
        deviceId: device.id,
        isRemove: true,
      );

      if (success) {
        final selectedIdAtRemoval = currentDevice?.id;
        _removedDeviceIds.add(device.id);
        deviceList.removeWhere((d) => d.id == device.id);
        final selectionVersionAtRemoval = _selectionVersion;
        final defaultVersionAtRemoval = _defaultVersion;
        await _removeSavedPreferenceIfCurrent(_defaultDeviceIdKey, device.id);
        await _removeSavedPreferenceIfCurrent(
          _lastSelectedDeviceIdKey,
          device.id,
        );

        if (deviceList.isEmpty) {
          selectedDeviceIndex.value = -1;
        } else if (_defaultVersion != defaultVersionAtRemoval &&
            defaultDeviceId.value != null) {
          final defaultIndex = deviceList.indexWhere(
            (item) => item.id == defaultDeviceId.value,
          );
          selectedDeviceIndex.value = defaultIndex >= 0 ? defaultIndex : 0;
        } else if (_selectionVersion != selectionVersionAtRemoval) {
          final latestId = _latestSelectedDeviceId;
          final latestIndex =
              latestId == null
                  ? -1
                  : deviceList.indexWhere((item) => item.id == latestId);
          selectedDeviceIndex.value = latestIndex >= 0 ? latestIndex : 0;
        } else {
          final currentIndex =
              selectedIdAtRemoval == null
                  ? -1
                  : deviceList.indexWhere(
                    (item) => item.id == selectedIdAtRemoval,
                  );
          selectedDeviceIndex.value = currentIndex >= 0 ? currentIndex : 0;
        }
        await _saveDeviceOrder();
        deviceList.refresh();
        _ok('已删除设备');
      }
    } catch (e) {
      _err('删除失败');
    }
  }

  /// 登出
  Future<void> logout() async {
    await AppController.to.logout();
  }

  void _err(String msg) => Get.snackbar(
    '错误',
    msg,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: HomePromptColors.error,
    colorText: HomePromptColors.label,
  );

  void _notice(String msg) => Get.snackbar(
    '提示',
    msg,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: HomePromptColors.notice,
    colorText: HomePromptColors.label,
  );

  void _ok(String msg) => Get.snackbar(
    '成功',
    msg,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: HomePromptColors.success,
    colorText: HomePromptColors.label,
    duration: const Duration(seconds: 1),
  );
}
