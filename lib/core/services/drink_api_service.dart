import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drink_api_signer.dart';

import '../models/account.dart';
import '../models/account_balance.dart';
import '../models/device_status.dart';
import '../models/wallet.dart';

/// 饮水操作的结果。
///
/// 携带服务端返回码与错误信息，使调用方能区分「登录已过期」
/// 「余额不足」「设备离线」等不同原因，而不是一律提示设备无响应。
class DrinkResult {
  const DrinkResult({
    required this.success,
    this.code,
    this.message,
    this.httpStatus,
    this.endpoint,
    this.transportError,
  });

  /// 服务端返回码为 0 时为真。
  final bool success;

  /// 服务端返回码；网络异常等未取得响应时为 null。
  final int? code;

  /// 服务端返回的错误信息；成功时为 null。
  final String? message;

  /// HTTP 状态码；请求未完成或未取得响应时为 null。
  ///
  /// 仅用于用户可复制的故障诊断，不参与业务判断。
  final int? httpStatus;

  /// 请求端点（如 `/dev/start`）；仅用于故障诊断。
  final String? endpoint;

  /// 网络层错误的简短描述（类型与 Dio 消息）；业务错误时为 null。
  final String? transportError;

  /// 登录态过期。服务端以 -99 表示。
  bool get isSessionExpired => code == -99;
}

/// 设备状态查询的结果：[DrinkResult] 的返回码语义加一个解析出的
/// [DeviceStatus]。
class DeviceStatusResult {
  const DeviceStatusResult({
    required this.success,
    this.code,
    this.message,
    this.status,
  });

  final bool success;

  /// 服务端返回码；网络异常等未取得响应时为 null。
  final int? code;

  /// 服务端返回的错误信息；成功时为 null。
  final String? message;

  /// 解析出的设备状态；响应形状异常时为 null。
  final DeviceStatus? status;

  bool get isSessionExpired => code == -99;
}

/// 一页账单列表及其是否还有下一页。
class BillListPage {
  const BillListPage({required this.records, required this.hasMore});

  final List<Map<String, dynamic>> records;
  final bool hasMore;
}

/// 带原始 `data` 的接口结果，供多账号积分/钱包功能解析。
///
/// [code] 为服务端返回码；网络失败或响应形状异常时为 null。
class ApiDataResult {
  const ApiDataResult({
    required this.success,
    this.code,
    this.message,
    this.data,
    this.httpStatus,
    this.transportError,
  });

  final bool success;
  final int? code;
  final String? message;
  final Object? data;
  final int? httpStatus;
  final String? transportError;

  bool get isSessionExpired => code == -99;
}

/// 惠生活798 饮水API服务
class DrinkApiService {
  static final DrinkApiService _instance = DrinkApiService._internal();
  factory DrinkApiService() => _instance;

  DrinkApiService._internal() {
    _tokenInitialized = _initToken();
  }

  /// 仅供测试使用的生成式构造。
  ///
  /// 生产代码必须继续用 `DrinkApiService()` 取单例。之所以要新开一个构造：
  /// Dart 里工厂构造不能作为超类构造器，子类必须重定向到一个生成式构造，
  /// 否则 `extends DrinkApiService` 直接编译失败。
  ///
  /// Token 初始化照常走 [_initToken]（它本身吞掉所有异常），这样即使误用于
  /// 生产也只是拿到一个未登录的服务，不会像预完成 Future 那样带着空
  /// Authorization 请求、被设备列表判定过期并清掉已保存的 Token。
  @visibleForTesting
  DrinkApiService.test({bool platformProbeEnabled = false}) {
    _platformProbeEnabled = platformProbeEnabled;
    _tokenInitialized = _initToken();
  }

  // 请求头与官方客户端对齐：只发 VersionCode 与 User-Agent，
  // Authorization 由 _authOptions() 按请求注入。
  // 历史上还发送 ApplicationType、Accept、Accept-Encoding、Connection，
  // 逆向确认官方客户端不使用这些头，故移除。
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: _baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: const {
        'VersionCode': _clientVersion,
        'User-Agent': 'Android_ilife798_$_clientVersion',
      },
    ),
  );
  final Map<String, dynamic> _token = {"uid": "", "eid": "", "token": ""};
  late final Future<void> _tokenInitialized;

  /// 当前注入的登录凭据来自设备通道（appToken）时为 true。
  /// 设备接口需要 ApplicationType=1,1 与 3.1.9 身份。
  bool _activeTokenIsApp = false;

  /// 平台探测会额外发一次积分任务请求；测试替身默认关闭，避免真实网络。
  bool _platformProbeEnabled = true;

  /// 当前账号的 Token 失效时通知上层，不在 API 层直接删除账号。
  void Function(String token)? onSessionExpired;

  String get activeToken => (_token["token"] as String?) ?? "";

  String get activeUid => (_token["uid"] as String?) ?? "";

  String get activeEid => (_token["eid"] as String?) ?? "";

  bool get activeTokenIsApp => _activeTokenIsApp;

  /// 由 AccountService 在切换或恢复账号时注入。
  void applyCredentials({
    required String uid,
    required String eid,
    required String token,
    bool appToken = false,
  }) {
    _token["uid"] = uid;
    _token["eid"] = eid;
    _token["token"] = token;
    _activeTokenIsApp = appToken;
  }

  void clearCredentials() {
    _token["uid"] = "";
    _token["eid"] = "";
    _token["token"] = "";
    _activeTokenIsApp = false;
  }

  /// 替换底层 HTTP adapter，仅供测试注入。
  void setHttpClientAdapter(HttpClientAdapter adapter) {
    _dio.httpClientAdapter = adapter;
  }

  /// 支付类型。91 为钱包支付，21 为支付宝免密支付（与官方客户端运行时
  /// 取值一致，经上游项目实测）。旧值 0 来自静态逆向、支付语义未确证。
  static const int walletPaymentType = 91;

  /// 接水次数。官方默认值，集中定义便于按实测调整。
  static const int _drinkCount = 1;

  static const String _baseUrl = "https://i.ilife798.com/api/v1";
  static const String _clientVersion = "3.1.8";

  /// 应用 Token（设备登录信息）使用的客户端版本与 User-Agent。
  /// 对照 life-798 `requestApp`：ApplicationType=1,1、VersionCode=3.1.9。
  static const String _appClientVersion = "3.1.9";

  /// 登录请求使用的官方 iOS 客户端身份与 API 版本（设备登录 / 1,1）。
  static const String _loginUserAgent =
      "iLife798/3.1.9 (iPhone; iOS 17.0; Scale/3.00) iOS_ilife798_3.1.9";
  static const String _loginVersionCode = "3.1.9";

  /// 积分登录（1,5）使用的官方 Android 身份与 API 版本。
  static const String _pointsLoginUserAgent = "WaterWidget/5.4.4 (Android)";
  static const String _pointsLoginVersionCode = "2.0.178";
  static const String _tokenKey = "drink_water_app_token";
  static const String _loginKey = "drink_water_app_is_login";

  Future<Options> _authOptions() async {
    await _tokenInitialized;
    return Options(
      headers: {
        'Authorization': _token['token'],
        if (_activeTokenIsApp) ...{
          'ApplicationType': '1,1',
          'VersionCode': _appClientVersion,
          'User-Agent': 'Android_ilife798_$_appClientVersion',
        },
      },
    );
  }

  /// 验证码/短信/登录按平台区分的请求档案。
  Map<String, String> _channelHeaders(TokenPlatform platform) {
    if (platform == TokenPlatform.main) {
      return {
        'ApplicationType': '1,5',
        'VersionCode': _pointsLoginVersionCode,
        'User-Agent': _pointsLoginUserAgent,
      };
    }
    return {
      'ApplicationType': '1,1',
      'VersionCode': _loginVersionCode,
      'User-Agent': 'Android_ilife798_$_loginVersionCode',
    };
  }

  /// 初始化Token
  ///
  /// 本地存储损坏时保持未登录状态，不能让 [_tokenInitialized]
  /// 变成失败 Future 拖垮所有认证请求。
  Future<void> _initToken() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? tokenStr = prefs.getString(_tokenKey);
      if (tokenStr != null) {
        final map = jsonDecode(tokenStr);
        if (map is! Map) {
          // 不是 JSON 对象：清掉坏数据，等待重新登录覆盖
          await prefs.remove(_tokenKey);
          return;
        }
        map.forEach((key, value) {
          _token[key] = value;
        });
        _activeTokenIsApp = map['isApp'] == true;
      }
    } catch (_) {
      // jsonDecode 失败等异常按未登录处理，坏数据会在下次登录时被覆盖
    }
  }

  /// 检查是否已登录
  Future<bool> isLoggedIn() async {
    await _tokenInitialized;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return (prefs.getBool(_loginKey) ?? false) &&
        (_token["token"] as String).isNotEmpty;
  }

  /// 获取图形验证码
  Future<Uint8List> getCaptcha({
    required String doubleRandom,
    required String timestamp,
    TokenPlatform platform = TokenPlatform.app,
  }) async {
    Options options = Options(
      responseType: ResponseType.bytes,
      headers: _channelHeaders(platform),
    );
    String url = "$_baseUrl/captcha/";
    Map<String, dynamic> params = {"s": doubleRandom, "r": timestamp};
    Response response = await _dio.get(
      url,
      queryParameters: params,
      options: options,
    );
    return response.data;
  }

  /// 发送短信验证码
  ///
  /// 与 [login] 一样区分「服务端拒绝」和「请求未完成」，避免把网络异常
  /// 说成「图形验证码错误」。验证码下发必须与随后登录的平台一致。
  Future<DrinkResult> sendSmsCode({
    required String doubleRandom,
    required String captcha,
    required String phone,
    TokenPlatform platform = TokenPlatform.app,
  }) async {
    Map<String, dynamic> data = {
      "s": doubleRandom,
      "authCode": captcha,
      "un": phone,
    };
    // 验证码下发接口不附加签名（官方实测形状）；只有 acc/login 需要签名。
    const url = "$_baseUrl/acc/login/code";

    try {
      final response = await _dio.post(
        url,
        data: data,
        options: Options(headers: _channelHeaders(platform)),
      );
      final result = response.data;
      if (result is! Map) {
        return const DrinkResult(success: false, message: '服务端返回格式异常');
      }
      if (result['code'] == 0) {
        return const DrinkResult(success: true, code: 0);
      }
      final message = result['msg'];
      return DrinkResult(
        success: false,
        code: result['code'] is int ? result['code'] : null,
        message: message is String && message.isNotEmpty ? message : '发送失败',
      );
    } on DioException catch (e) {
      return DrinkResult(success: false, message: '网络错误：${e.message}');
    } catch (e) {
      return DrinkResult(success: false, message: '请求失败：$e');
    }
  }

  /// 登录
  ///
  /// 返回值区分三种失败，避免把解析失败或网络异常一律说成「验证码错误」：
  /// - [DrinkResult.success] 为真：登录成功
  /// - [DrinkResult.code] 非 null：服务端明确拒绝，[DrinkResult.message] 是其原因
  /// - [DrinkResult.code] 为 null：请求未完成或响应无法解析，[DrinkResult.message]
  ///   为具体的技术原因
  Future<DrinkResult> login({
    required String phone,
    required String smsCode,
    TokenPlatform platform = TokenPlatform.app,
  }) async {
    // 参数集与官方一致：只发 un、authCode；这两个参数同时参与登录签名。
    // 曾多传 cid/openCode，它们会改变签名覆盖的参数集，服务端返回「验签失败」。
    final Map<String, dynamic> data = {
      "authCode": smsCode,
      "un": phone,
    };

    // 两个平台使用不同的签名固定串。设备登录沿用官方 iOS 3.1.9 身份；
    // 积分登录使用 ApplicationType=1,5 / 2.0.178 / WaterWidget 身份。
    final isApp = platform != TokenPlatform.main;
    final sign = DrinkApiSigner.loginSign(
      data,
      salt: isApp
          ? DrinkApiSigner.loginSalt
          : DrinkApiSigner.pointsLoginSalt,
    );
    final url = "$_baseUrl/acc/login?sign=$sign";
    final options = isApp
        ? Options(headers: {
            "User-Agent": _loginUserAgent,
            "VersionCode": _loginVersionCode,
          })
        : Options(headers: _channelHeaders(TokenPlatform.main));

    try {
      final response = await _dio.post(url, data: data, options: options);
      final result = response.data;

      if (result is! Map) {
        return const DrinkResult(
          success: false,
          message: '服务端返回格式异常',
        );
      }

      final code = result['code'];
      if (code != 0) {
        final message = result['msg'];
        return DrinkResult(
          success: false,
          code: code is int ? code : null,
          message: message is String && message.isNotEmpty ? message : '登录被拒绝',
        );
      }

      // code == 0 即登录成功。凭据字段缺失属于响应形状问题，
      // 不能反过来说成「验证码错误」——那会掩盖真实故障。
      final payload = result['data'];
      final account = payload is Map ? payload['al'] : null;
      if (account is! Map) {
        return const DrinkResult(
          success: false,
          message: '登录已被接受，但响应缺少账号信息，请反馈此问题',
        );
      }

      await _saveLoginToken({
        "uid": account['uid'] ?? "",
        "eid": account['eid'] ?? "",
        "token": account['token'] ?? "",
      }, appToken: isApp);
      return const DrinkResult(success: true, code: 0);
    } on DioException catch (e) {
      return DrinkResult(success: false, message: '网络错误：${e.message}');
    } catch (e) {
      return DrinkResult(success: false, message: '解析响应失败：$e');
    }
  }

  /// 探测一条候选 Token，不读取、不覆盖当前登录态。
  ///
  /// 导入批次时逐条验证不会影响正在使用的账号。
  Future<TokenProbeResult> probeToken(String token) async {
    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) {
      return const TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: 'Token 为空',
      );
    }

    try {
      final response = await _dio.get(
        "$_baseUrl/ui/app/master",
        options: Options(headers: {"Authorization": normalizedToken}),
      );
      return _parseProbeResponse(response.data);
    } on DioException catch (e) {
      return TokenProbeResult.failure(
        TokenProbeFailure.unreachable,
        message: '网络错误：${e.message}',
      );
    } catch (e) {
      return TokenProbeResult.failure(
        TokenProbeFailure.unreachable,
        message: '解析响应失败：$e',
      );
    }
  }

  /// 推断一条 token 属于设备通道还是积分通道。
  ///
  /// 使用积分任务列表的 `stype` 交集：只剩 `{1}` 为设备 token，只剩 `{5}`
  /// 为积分 token。接口失败、字段缺失或交集冲突返回 unknown，调用方保留
  /// 用户填写的位置，不擅自改写。
  Future<TokenPlatform> detectTokenPlatform(String token) async {
    if (!_platformProbeEnabled) return TokenPlatform.unknown;
    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) return TokenPlatform.unknown;

    try {
      final response = await _dio.get(
        "$_baseUrl/acc/score/mission-lst",
        options: _tokenOptions(normalizedToken, appToken: false),
      );
      final body = response.data;
      if (body is! Map) return TokenPlatform.unknown;
      final code = body['code'];
      final codeValue = code is int ? code : int.tryParse('$code');
      if (codeValue != 0) return TokenPlatform.unknown;

      final payload = body['data'];
      final missions = payload is Map ? payload['missions'] : null;
      if (missions is! List || missions.isEmpty) return TokenPlatform.unknown;

      var applicable = <int>{1, 5};
      for (final item in missions) {
        if (item is! Map) return TokenPlatform.unknown;
        final stype = item['stype'];
        if (stype is! List || stype.isEmpty) return TokenPlatform.unknown;
        final types = <int>{};
        for (final raw in stype) {
          final value = raw is int ? raw : int.tryParse('$raw');
          if (value == null || (value != 1 && value != 5)) {
            return TokenPlatform.unknown;
          }
          types.add(value);
        }
        applicable = applicable.intersection(types);
        if (applicable.isEmpty) return TokenPlatform.unknown;
      }

      if (applicable.length != 1) return TokenPlatform.unknown;
      return applicable.single == 1
          ? TokenPlatform.app
          : TokenPlatform.main;
    } catch (_) {
      return TokenPlatform.unknown;
    }
  }

  TokenProbeResult _parseProbeResponse(dynamic data) {
    if (data is! Map) {
      return const TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: '服务端返回格式异常',
      );
    }

    final code = data['code'];
    final codeValue = code is int ? code : int.tryParse('$code');
    final message = data['msg'] is String ? data['msg'] as String : null;

    if (codeValue == -99) {
      return TokenProbeResult.failure(
        TokenProbeFailure.expired,
        message: message,
        code: codeValue,
      );
    }
    if (codeValue == -98) {
      return TokenProbeResult.failure(
        TokenProbeFailure.rateLimited,
        message: message,
        code: codeValue,
      );
    }
    if (codeValue != 0) {
      return TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: message,
        code: codeValue,
      );
    }

    final payload = data['data'];
    final account = payload is Map ? payload['account'] : null;
    if (account is! Map) {
      return const TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: 'Token 无效或已过期',
      );
    }

    final rawPhone = _probeString(account, const ['pn', 'phone', 'un']);
    return TokenProbeResult.valid(
      uid: _probeString(account, const ['id', 'uid']),
      eid: _probeString(account, const ['eid']),
      phone: rawPhone.replaceAll(RegExp(r'[^0-9]'), ''),
      name: _probeString(account, const ['name', 'nickName', 'nickname']),
    );
  }

  String _probeString(Map account, List<String> keys) {
    for (final key in keys) {
      final value = account[key];
      if (value is String && value.trim().isNotEmpty && value != 'null') {
        return value.trim();
      }
    }
    return '';
  }

  Future<void> _saveLoginToken(
    Map<String, dynamic> tokenData, {
    required bool appToken,
  }) async {
    // 防止启动时尚未读完旧 Token，随后覆盖刚保存的新 Token。
    await _tokenInitialized;
    _token["uid"] = tokenData["uid"] ?? "";
    _token["eid"] = tokenData["eid"] ?? "";
    _token["token"] = tokenData["token"] ?? "";
    _activeTokenIsApp = appToken;
    _token["isApp"] = appToken;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, jsonEncode(_token));
    await prefs.setBool(_loginKey, true);
  }

  /// 登出
  Future<void> logout() async {
    await _tokenInitialized;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_loginKey, false);
    await prefs.remove(_tokenKey);
    _token["uid"] = "";
    _token["eid"] = "";
    _token["token"] = "";
  }

  /// 获取设备列表
  Future<List<Map<String, dynamic>>> getDeviceList() async {
    String url = "$_baseUrl/ui/app/master";
    Options options = await _authOptions();

    try {
      Response response = await _dio.get(url, options: options);
      final result = response.data;
      final data = result is Map ? result["data"] : null;
      final code = result is Map ? result["code"] : null;
      final codeValue = code is int ? code : int.tryParse('$code');

      // Only an explicit auth failure may expire the account. A 5xx body with
      // no data is a server problem, not proof that the token is invalid.
      final expired =
          codeValue == -99 ||
          (codeValue == 0 && data is Map && data["account"] == null);
      if (expired) {
        // 账号失效只上报，不删除账号：上层据此标记状态，账号仍可管理。
        onSessionExpired?.call(activeToken);
        return [{"id": "error", "name": "登录已过期"}];
      }

      if (data is! Map || data["account"] == null || data["favos"] == null) {
        return [];
      }

      final List favos = data["favos"];
      return favos
          .whereType<Map>()
          .map<Map<String, dynamic>>(_deviceSummary)
          .toList()
          .reversed
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// 从 `master.favos[*]` 的完整 `DeviceInfo` 中提取本应用需要的字段。
  ///
  /// 只写入实际存在的详情字段：服务端不下发 `bm`/`addr`/`memo` 时，返回的
  /// map 仍然只有 `id` + `name`，与旧契约保持一致。嵌套的 `parts` 原样
  /// 交给 `DevicePart.fromJson` 解析，避免两处各写一套容错。
  static Map<String, dynamic> _deviceSummary(Map<dynamic, dynamic> raw) {
    final summary = <String, dynamic>{
      "id": raw["id"].toString(),
      "name": raw["name"].toString(),
    };

    final memo = raw["memo"];
    if (memo is String && memo.trim().isNotEmpty) {
      summary["memo"] = memo.trim();
    }

    final address = _deviceAddress(raw["addr"]);
    if (address != null) {
      summary["address"] = address;
    }

    final status = _intOrNull(raw["status"]);
    if (status != null) {
      summary["status"] = status;
    }

    final gene = raw["gene"];
    if (gene is Map) {
      final geneStatus = _intOrNull(gene["status"]);
      if (geneStatus != null) {
        summary["geneStatus"] = geneStatus;
      }
    }

    final bm = raw["bm"];
    if (bm is Map) {
      final unit = bm["unit"];
      if (unit is String && unit.trim().isNotEmpty) {
        summary["unit"] = unit.trim();
      }
      final parts = bm["parts"];
      if (parts is List) {
        final parsed = parts
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (parsed.isNotEmpty) {
          summary["parts"] = parsed;
        }
      }
    }

    return summary;
  }

  /// 拼接 `DeviceInfo.addr`：省市县级联，去掉直辖市省市同名造成的重复。
  static String? _deviceAddress(dynamic raw) {
    if (raw is! Map) return null;
    final segments = <String>[];
    for (final key in const ["prov", "city", "dist", "detail"]) {
      final value = raw[key];
      if (value is! String) continue;
      final text = value.trim();
      if (text.isEmpty) continue;
      if (segments.isNotEmpty && segments.last == text) continue;
      segments.add(text);
    }
    return segments.isEmpty ? null : segments.join();
  }

  static int? _intOrNull(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  /// 收藏/取消收藏设备
  ///
  /// `remove` 以 1/0 上线（与官方一致，上游实测形状）；
  /// 布尔 true/false 的形式未实测过。
  Future<bool> toggleFavoriteDevice({
    required String deviceId,
    required bool isRemove,
  }) async {
    String url = "$_baseUrl/dev/favo";
    Options options = await _authOptions();

    Map<String, dynamic> params = {"did": deviceId, "remove": isRemove ? 1 : 0};

    try {
      Response response = await _dio.get(
        url,
        queryParameters: params,
        options: options,
      );
      return response.data["code"] == 0;
    } catch (e) {
      return false;
    }
  }

  /// 开始接水
  ///
  /// [ptype] 缺省为钱包支付（91），它是唯一的开始请求类型；被拒时
  /// 调用方按错误码如实提示，不存在改用其他支付方式的重试。
  ///
  /// [authToken] 仅供设备登录被拒后的同账号回退使用；传入时只覆盖本次
  /// 请求的 Authorization，不改变服务当前保存的登录态。
  Future<DrinkResult> startDrinking({
    required String deviceId,
    int ptype = walletPaymentType,
    String? authToken,
  }) async {
    const endpoint = '/dev/start';
    String url = "$_baseUrl$endpoint";
    final options = authToken == null
        ? await _authOptions()
        : Options(headers: {'Authorization': authToken});

    // 业务参数对齐官方：did、upgrade、ptype、args、rcp、cnt。
    // args 对饮水设备为空串（官方仅在洗衣机、吹风机、触碰开锁三类设备填 JSON）。
    Map<String, dynamic> params = {
      "did": deviceId,
      "upgrade": true,
      "ptype": ptype,
      "args": "",
      "rcp": false,
      "cnt": _drinkCount,
    };


    try {
      Response response = await _dio.get(
        url,
        queryParameters: params,
        options: options,
      );
      return _toResult(
        response.data,
        endpoint: endpoint,
        httpStatus: response.statusCode,
      );
    } on DioException catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: _transportDescription(e),
      );
    } catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: e.runtimeType.toString(),
      );
    }
  }

  /// 同步账户级积分抵扣开关。
  ///
  /// 服务端结算级联（积分 → 钱包 → 支付宝）只有在账户开关 useScore
  /// 开启时才扣积分；官方 App 在设备支付页提供「开启自动抵扣」开关，
  /// 参考客户端 ilife798 在每次启动设备前以 `POST acc/upt
  /// {"useScore":1}` 同步。与所有非登录请求一致：不签名、不带
  /// ApplicationType（官方 iOS 客户端不发送该头）。
  Future<DrinkResult> setUseScore({int value = 1}) async {
    const endpoint = '/acc/upt';
    String url = "$_baseUrl$endpoint";
    Options options = await _authOptions();

    try {
      Response response = await _dio.post(
        url,
        data: {"useScore": value},
        options: options,
      );
      return _toResult(
        response.data,
        endpoint: endpoint,
        httpStatus: response.statusCode,
      );
    } on DioException catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: _transportDescription(e),
      );
    } catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: e.runtimeType.toString(),
      );
    }
  }

  /// 结束接水
  ///
  /// `rcp=false` 与官方客户端一致（上游实测形状）。
  Future<DrinkResult> stopDrinking({required String deviceId}) async {
    const endpoint = '/dev/end';
    String url = "$_baseUrl$endpoint";
    Options options = await _authOptions();

    Map<String, dynamic> params = {"did": deviceId, "rcp": false};

    try {
      Response response = await _dio.get(
        url,
        queryParameters: params,
        options: options,
      );
      return _toResult(
        response.data,
        endpoint: endpoint,
        httpStatus: response.statusCode,
      );
    } on DioException catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: _transportDescription(e),
      );
    } catch (e) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        transportError: e.runtimeType.toString(),
      );
    }
  }

  /// 把服务端响应转为 [DrinkResult]。
  ///
  /// 响应形状为 `{"code": <int>, "msg": <string>}`。
  DrinkResult _toResult(
    dynamic data, {
    String? endpoint,
    int? httpStatus,
  }) {
    if (data is! Map) {
      return DrinkResult(
        success: false,
        endpoint: endpoint,
        httpStatus: httpStatus,
      );
    }
    final code = data['code'];
    final message = data['msg'];
    return DrinkResult(
      success: code == 0,
      code: code is int ? code : null,
      message: message is String && message.isNotEmpty ? message : null,
      endpoint: endpoint,
      httpStatus: httpStatus,
    );
  }

  static String _transportDescription(DioException error) {
    final parts = <String>[error.type.name];
    final status = error.response?.statusCode;
    if (status != null) parts.add('HTTP $status');
    final message = error.message;
    if (message != null && message.isNotEmpty) parts.add(message);
    return parts.join(' · ');
  }

  /// 检查设备状态
  ///
  /// 出错时按“仍在使用”处理（返回 false），避免网络抖动导致提前自动结算。
  Future<bool> isDeviceAvailable({required String deviceId}) async {
    final result = await deviceStatus(deviceId: deviceId);
    if (!result.success || result.status == null) return false;
    return result.status!.isAvailable;
  }

  /// 查询设备状态并解析为 [DeviceStatus]。
  ///
  /// 请求形状对齐官方客户端：`did` + `more=false`，不带 `promo`、
  /// 不带 `sign`（上游实测形状）。
  Future<DeviceStatusResult> deviceStatus({required String deviceId}) async {
    String url = "$_baseUrl/ui/app/dev/status";
    Options options = await _authOptions();

    Map<String, dynamic> params = {"did": deviceId, "more": false};

    try {
      Response response = await _dio.get(
        url,
        queryParameters: params,
        options: options,
      );
      final data = response.data;
      if (data is! Map || data['code'] != 0) {
        final code = data is Map && data['code'] is int ? data['code'] : null;
        final message = data is Map && data['msg'] is String ? data['msg'] : null;
        return DeviceStatusResult(
          success: false,
          code: code,
          message: message,
        );
      }
      return DeviceStatusResult(
        success: true,
        code: 0,
        status: DeviceStatus.fromJson(data['data']),
      );
    } catch (e) {
      return const DeviceStatusResult(success: false);
    }
  }

  /// 扫码解析设备：用二维码末段换取真实设备 ID（`qr/use`）。
  ///
  /// 返回解析出的设备 ID；无法解析时为空串，调用方可回退二维码末段。
  /// [qrId] 为空时直接返回空串，不发起请求。
  Future<String> resolveQrDevice({required String qrId}) async {
    if (qrId.isEmpty) return '';

    String url = "$_baseUrl/qr/use";
    Options options = await _authOptions();

    try {
      Response response = await _dio.get(
        url,
        queryParameters: {"id": qrId},
        options: options,
      );
      final data = response.data;
      if (data is! Map || data['code'] != 0) return '';
      final payload = data['data'];
      final dev = payload is Map ? payload['dev'] : null;
      if (dev is! Map) return '';
      return dev['id']?.toString() ?? '';
    } catch (e) {
      return '';
    }
  }

  /// 查询账户余额：钱包（`/acc/wallet/owner`）与积分（`/acc/score/acc-score`）。
  ///
  /// 两个接口并行请求，形状对照 life-798 已核验实现（无签名、仅
  /// Authorization）。未登录不发请求；某侧失败该侧为 null，全部失败
  /// 返回 null。解析失败不抛错。
  ///
  /// 传入 [mainToken] / [appToken] 时按账号实际 Token 选择通道：
  /// 钱包只用 `appToken`，积分主 Token 优先、缺失时回退 `appToken`。
  /// 不传时保留活动 Token 的旧行为，供无账号服务的兼容路径使用。
  Future<AccountBalance?> accountBalance({
    String? mainToken,
    String? appToken,
  }) async {
    if (!await isLoggedIn()) return null;
    final explicit = mainToken != null || appToken != null;
    final walletFuture =
        explicit ? _explicitWalletFuture(appToken) : _fetchWalletYuan();
    final scoreFuture =
        explicit
            ? _explicitScoreFuture(mainToken: mainToken, appToken: appToken)
            : _fetchScore();
    final walletYuan = await walletFuture;
    final score = await scoreFuture;
    final balance = AccountBalance(walletYuan: walletYuan, score: score);
    if (balance.walletYuan == null && balance.score == null) return null;
    return balance;
  }

  Future<double?> _explicitWalletFuture(String? appToken) {
    if (appToken == null || appToken.isEmpty) {
      return Future<double?>.value(null);
    }
    return _fetchWalletYuanForToken(appToken);
  }

  Future<int?> _explicitScoreFuture({
    required String? mainToken,
    required String? appToken,
  }) {
    if (mainToken != null && mainToken.isNotEmpty) {
      return _fetchScoreForToken(mainToken, appToken: false);
    }
    if (appToken != null && appToken.isNotEmpty) {
      return _fetchScoreForToken(appToken, appToken: true);
    }
    return Future<int?>.value(null);
  }

  /// 钱包余额（指定应用 Token）：按钱包页默认选中项取第一项。
  ///
  /// 服务端形状为 `data.aw`（主钱包）与 `data.eps[]`（分端点钱包）；
  /// 顺序与 [parseWallets] 一致，因此与钱包页默认钱包相同。
  Future<double?> _fetchWalletYuanForToken(String appToken) async {
    try {
      final Response response = await _dio.get(
        "$_baseUrl/acc/wallet/owner",
        options: _tokenOptions(appToken, appToken: true),
      );
      final body = response.data;
      if (body is! Map) return null;
      final wallets = parseWallets(_stringKeyMap(body));
      if (wallets == null || wallets.isEmpty) return null;
      return wallets.first.balance;
    } catch (_) {
      return null;
    }
  }

  /// 可用积分（指定 Token）：主 Token 用 `1,5`，应用 Token 用 `1,1`。
  Future<int?> _fetchScoreForToken(
    String token, {
    required bool appToken,
  }) async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/acc/score/acc-score",
        options: _tokenOptions(token, appToken: appToken),
      );
      return _parseScore(response.data);
    } catch (_) {
      return null;
    }
  }

  Future<double?> _fetchWalletYuan() async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/acc/wallet/owner",
        options: await _authOptions(),
      );
      final data = _successData(response.data);
      if (data == null) return null;
      return _parseWalletYuan(data, endpointId: _token["eid"]?.toString());
    } catch (_) {
      return null;
    }
  }

  Future<int?> _fetchScore() async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/acc/score/acc-score",
        options: await _authOptions(),
      );
      return _parseScore(response.data);
    } catch (_) {
      return null;
    }
  }

  int? _parseScore(dynamic body) {
    final data = _successData(body);
    if (data == null) return null;
    final score = data['validScore'];
    // 服务端可能把整数积分发成 JSON double（4200.0），一并接受。
    return score is num ? score.toInt() : int.tryParse('$score');
  }

  /// 钱包余额：优先取端点 ID 匹配账户 eid 的唯一条目，否则仅当
  /// 全部条目唯一时取那一条；无法唯一判定时不猜测，返回 null。
  ///
  /// 服务端形状为 `data.aw`（主钱包）与 `data.eps[]`（分端点钱包），
  /// 各条目带 `id`（端点）与 `balance`（元）。对照 life-798
  /// `WalletResponseParser.dashboardBalance` 的已核验语义。
  double? _parseWalletYuan(Map<dynamic, dynamic> data, {String? endpointId}) {
    final entries = <Map<dynamic, dynamic>>[
      if (data['aw'] is Map) data['aw'] as Map<dynamic, dynamic>,
      if (data['eps'] is List)
        ...(data['eps'] as List).whereType<Map<dynamic, dynamic>>(),
    ];
    double? balanceOf(Map<dynamic, dynamic> entry) {
      final value = entry['balance'];
      return value is num ? value.toDouble() : null;
    }
    if (endpointId != null && endpointId.isNotEmpty) {
      final matched = entries
          .where((entry) => entry['id']?.toString() == endpointId)
          .toList();
      if (matched.length == 1) return balanceOf(matched.single);
    }
    if (entries.length == 1) return balanceOf(entries.single);
    return null;
  }

  /// 账单列表：按页读取结算记录（`/bill/lst-owner`）。
  ///
  /// 请求失败或形状异常返回空列表，由调用方按「暂未出账」处理。
  Future<List<Map<String, dynamic>>> billList() async {
    final page = await billListPage();
    return page?.records ?? const [];
  }

  /// 账单列表分页：`/bill/lst-owner?page=n&size=20`。
  ///
  /// 传入 [token] 时按该 Token 请求；账单接口应传应用 Token 并置
  /// [appToken] 为 true。不传时保留活动 Token 的旧行为。
  ///
  /// 服务端已验证的返回形状是 `data` 直接为数组；同时兼容部分环境返回
  /// `data.records/items/list` 包装。只有形状无法识别或请求失败时返回 null，
  /// 空数组表示成功但没有记录。
  Future<BillListPage?> billListPage({
    int page = 0,
    String? token,
    bool appToken = false,
  }) async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/bill/lst-owner",
        queryParameters: {"page": page, "size": _billPageSize},
        options: token == null
            ? await _authOptions()
            : _tokenOptions(token, appToken: appToken),
      );
      final body = response.data;
      if (body is! Map || body['code'] != 0) return null;

      final data = body['data'];
      if (data is List) {
        final records = data.whereType<Map>().map(_stringKeyMap).toList();
        return BillListPage(
          records: records,
          hasMore: records.length >= _billPageSize,
        );
      }
      if (data is Map) {
        final rawRecords = data['records'] ?? data['items'] ?? data['list'];
        if (rawRecords is! List) return null;
        final records = rawRecords.whereType<Map>().map(_stringKeyMap).toList();
        final explicitHasMore = data['hasMore'];
        final total = data['total'];
        final size = data['size'] ?? data['pageSize'] ?? _billPageSize;
        final hasMore =
            explicitHasMore is bool
                ? explicitHasMore
                : total is num && size is num && size > 0
                ? (page + 1) * size < total
                : records.length >= _billPageSize;
        return BillListPage(records: records, hasMore: hasMore);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 积分消费流水：`/acc/score/score-lst?page=0&size=200&hasCount=1`。
  ///
  /// 传入 [token] 时按该 Token 请求；主 Token 用 `1,5`，应用 Token 需置
  /// [appToken] 为 true。不传时保留活动 Token 的旧行为。
  ///
  /// 返回原始记录，由模型层筛选 `type=107` 并用 `data.sn` 对齐账单。
  /// 失败或形状异常返回 null，调用方据此区分「没有积分记录」与「查询失败」。
  Future<List<Map<String, dynamic>>?> scoreLogList({
    String? token,
    bool appToken = false,
  }) async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/acc/score/score-lst",
        queryParameters: const {"page": 0, "size": 200, "hasCount": 1},
        options: token == null
            ? await _authOptions()
            : _tokenOptions(token, appToken: appToken),
      );
      final body = response.data;
      if (body is! Map || body['code'] != 0) return null;

      final data = body['data'];
      if (data is List) {
        return data.whereType<Map>().map(_stringKeyMap).toList();
      }
      if (data is Map) {
        final rawRecords = data['records'] ?? data['items'] ?? data['list'];
        if (rawRecords is List) {
          return rawRecords.whereType<Map>().map(_stringKeyMap).toList();
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static const int _billPageSize = 20;

  /// 账单详情（`/bill/view-full`），积分抵扣只在这里的 promo 里。
  ///
  /// 失败或形状异常返回 null。
  Future<Map<String, dynamic>?> billDetail({required String billId}) async {
    try {
      Response response = await _dio.get(
        "$_baseUrl/bill/view-full",
        queryParameters: {"id": billId},
        options: await _authOptions(),
      );
      final data = _successData(response.data);
      final bill = data?['bill'];
      return bill is Map ? _stringKeyMap(bill) : null;
    } catch (_) {
      return null;
    }
  }

  // ===== 多账号积分与消费记录 / 钱包 =====

  /// 请求头：主 Token 用 ApplicationType=1,5；应用 Token 用 1,1 + 3.1.9。
  Options _tokenOptions(String token, {required bool appToken}) {
    return Options(
      headers: {
        'Authorization': token,
        'ApplicationType': appToken ? '1,1' : '1,5',
        if (appToken) 'VersionCode': _appClientVersion,
        if (appToken) 'User-Agent': 'Android_ilife798_$_appClientVersion',
      },
    );
  }

  Future<ApiDataResult> _authorizedRequest(
    String method,
    String path,
    String token, {
    required bool appToken,
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    if (token.isEmpty) {
      return const ApiDataResult(success: false, message: '缺少登录信息');
    }
    try {
      final Response response = await _dio.request(
        "$_baseUrl$path",
        data: body,
        queryParameters: query,
        options: _tokenOptions(token, appToken: appToken).copyWith(
          method: method,
        ),
      );
      final payload = response.data;
      if (payload is! Map) {
        return ApiDataResult(
          success: false,
          message: '服务端返回格式异常',
          httpStatus: response.statusCode,
        );
      }
      final code = payload['code'];
      final codeValue = code is int
          ? code
          : code is num
          ? code.toInt()
          : int.tryParse('$code');
      final message = payload['msg'];
      return ApiDataResult(
        success: codeValue == 0,
        code: codeValue,
        message: message is String && message.isNotEmpty ? message : null,
        data: payload['data'],
        httpStatus: response.statusCode,
      );
    } on DioException catch (e) {
      return ApiDataResult(
        success: false,
        message: '网络错误：${e.message}',
        httpStatus: e.response?.statusCode,
        transportError: e.type.name,
      );
    } catch (e) {
      return ApiDataResult(success: false, message: '请求失败：$e');
    }
  }

  /// 积分概览：`/acc/score/mission-lst`。
  Future<ApiDataResult> scoreOverviewForToken(
    String token, {
    bool appToken = false,
  }) => _authorizedRequest(
    'GET',
    '/acc/score/mission-lst',
    token,
    appToken: appToken,
  );

  /// 积分明细：`/acc/score/score-lst?page=0&size=200&hasCount=1`。
  Future<ApiDataResult> scoreLogsForToken(
    String token, {
    bool appToken = false,
  }) => _authorizedRequest(
    'GET',
    '/acc/score/score-lst',
    token,
    appToken: appToken,
    query: const {'page': 0, 'size': 200, 'hasCount': 1},
  );

  /// 指定账号的账单页：`/bill/lst-owner?page=n&size=20`（应用 Token）。
  Future<ApiDataResult> billListForToken(
    String appToken, {
    int page = 0,
  }) => _authorizedRequest(
    'GET',
    '/bill/lst-owner',
    appToken,
    appToken: true,
    query: {'page': page, 'size': _billPageSize},
  );

  /// 账单详情：`/bill/view-full?id=<billId>`（应用 Token）。
  Future<ApiDataResult> billDetailForToken(
    String appToken,
    String billId,
  ) => _authorizedRequest(
    'GET',
    '/bill/view-full',
    appToken,
    appToken: true,
    query: {'id': billId},
  );

  /// 钱包列表：`/acc/wallet/owner`（应用 Token）。
  Future<ApiDataResult> walletOwnerForToken(String appToken) =>
      _authorizedRequest('GET', '/acc/wallet/owner', appToken, appToken: true);

  /// 可用积分：`/acc/score/acc-score`（应用 Token）。
  Future<ApiDataResult> appScoreForToken(String appToken) =>
      _authorizedRequest('GET', '/acc/score/acc-score', appToken, appToken: true);

  /// 指定钱包端点的充值产品。
  Future<ApiDataResult> rechargeProductsForToken(
    String appToken,
    String endpointId,
  ) => _authorizedRequest(
    'GET',
    '/prd/lst',
    appToken,
    appToken: true,
    query: {
      'eid': endpointId,
      'type': 1,
      'status': 1,
      'all': false,
      'did': '',
      'page': 0,
      'size': 100,
      'hasCount': false,
    },
  );

  /// 创建充值订单。
  Future<ApiDataResult> createRechargeOrderForToken(
    String appToken,
    Map<String, dynamic> body,
  ) => _authorizedRequest(
    'POST',
    '/bill/save',
    appToken,
    appToken: true,
    body: body,
  );

  /// 支付宝预支付串：`/trans/prepay/21?id=<orderId>`。
  Future<ApiDataResult> prepayAlipayForToken(
    String appToken,
    String orderId,
  ) => _authorizedRequest(
    'GET',
    '/trans/prepay/21',
    appToken,
    appToken: true,
    query: {'id': orderId},
  );

  /// 积分兑换：`POST /acc/score/score-use`。
  Future<ApiDataResult> exchangeScoreForToken(
    String appToken,
    Map<String, dynamic> body,
  ) => _authorizedRequest(
    'POST',
    '/acc/score/score-use',
    appToken,
    appToken: true,
    body: body,
  );

  Map<String, dynamic>? _successData(dynamic body) {
    if (body is! Map || body['code'] != 0) return null;
    final data = body['data'];
    return data is Map ? _stringKeyMap(data) : null;
  }

  Map<String, dynamic> _stringKeyMap(Map<dynamic, dynamic> value) =>
      value.map((key, value) => MapEntry('$key', value));
}
