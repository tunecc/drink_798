import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/services/account_service.dart';
import '../../core/services/drink_api_service.dart';
import '../home/home_page.dart';
import '../shared/water_notice.dart';

/// 登录页面控制器
class LoginController extends GetxController {
  LoginController({
    DrinkApiService? apiService,
    AccountService? accountService,
    VoidCallback? onLoginSuccess,
  }) : _apiService = apiService ?? DrinkApiService(),
       accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : AccountService()),
       _navigateHome =
           onLoginSuccess ?? (() => Get.offAll(() => const HomePage()));

  final DrinkApiService _apiService;
  final AccountService accountService;
  final VoidCallback _navigateHome;

  // 输入控制器
  final phoneController = TextEditingController();
  final captchaController = TextEditingController();
  final smsCodeController = TextEditingController();
  final tokenController = TextEditingController();

  // 状态
  final RxBool isLoading = false.obs;
  final RxBool isSendingSms = false.obs;
  final RxBool isSmsSent = false.obs;
  final RxBool isTokenLogin = false.obs;
  final Rx<TokenPlatform> loginPlatform = TokenPlatform.app.obs;
  final Rx<Uint8List?> captchaImage = Rx<Uint8List?>(null);

  // 随机参数
  String _doubleRandom = "";
  String _timestamp = "";
  int _captchaRequest = 0;

  @override
  void onInit() {
    super.onInit();
    refreshCaptcha();
  }

  @override
  void onClose() {
    phoneController.dispose();
    captchaController.dispose();
    smsCodeController.dispose();
    tokenController.dispose();
    super.onClose();
  }

  /// 刷新图形验证码
  Future<void> refreshCaptcha() async {
    final request = ++_captchaRequest;
    try {
      _doubleRandom = Random().nextDouble().toString();
      _timestamp = DateTime.now().millisecondsSinceEpoch.toString();

      final data = await _apiService.getCaptcha(
        doubleRandom: _doubleRandom,
        timestamp: _timestamp,
        platform: loginPlatform.value,
      );
      // 平台切换或连续刷新时，只采用最后一次请求的结果，避免旧图片
      // 与当前平台的验证码 key 对不上。
      if (request != _captchaRequest) return;
      captchaImage.value = data;
    } catch (e) {
      if (request != _captchaRequest) return;
      WaterNotice.error('获取验证码失败，请点击重试');
    }
  }

  /// 切换“设备登录 / 积分登录”。旧平台的短信验证码不能复用，因此重置
  /// 已发送状态并刷新图形验证码。
  void selectPlatform(TokenPlatform platform) {
    if (loginPlatform.value == platform) return;
    loginPlatform.value = platform;
    isSmsSent.value = false;
    smsCodeController.clear();
    captchaController.clear();
    refreshCaptcha();
  }

  /// 发送短信验证码
  Future<void> sendSmsCode() async {
    if (phoneController.text.isEmpty) {
      WaterNotice.notice('请输入手机号');
      return;
    }
    if (captchaController.text.isEmpty) {
      WaterNotice.notice('请输入图形验证码');
      return;
    }

    isSendingSms.value = true;
    final platform = loginPlatform.value;
    try {
      final result = await _apiService.sendSmsCode(
        doubleRandom: _doubleRandom,
        captcha: captchaController.text,
        phone: phoneController.text,
        platform: platform,
      );
      // 请求期间切换平台时，这一次验证码属于旧平台，不能推进流程。
      if (loginPlatform.value != platform) return;

      if (result.success) {
        isSmsSent.value = true;
        WaterNotice.success('验证码已发送至 ${phoneController.text}');
      } else {
        // 透出服务端原因，区分「图形验证码错误」与网络/格式异常
        WaterNotice.error(result.message ?? '发送失败');
        refreshCaptcha();
      }
    } catch (e) {
      WaterNotice.error('发送失败：$e');
    } finally {
      isSendingSms.value = false;
    }
  }

  /// 登录
  Future<void> login() async {
    if (phoneController.text.isEmpty) {
      WaterNotice.notice('请输入手机号');
      return;
    }
    if (smsCodeController.text.isEmpty) {
      WaterNotice.notice('请输入短信验证码');
      return;
    }

    isLoading.value = true;
    try {
      final platform = loginPlatform.value;
      final result = await _apiService.login(
        phone: phoneController.text,
        smsCode: smsCodeController.text,
        platform: platform,
      );

      if (result.success) {
        // 短信登录已经把新凭据写进了 DrinkApiService；必须同步登记到账号
        // 仓库，否则下次启动会用仓库里的旧 current 覆盖 legacy token。
        final adopted = await accountService.adoptActiveSession(
          phone: phoneController.text,
          platform: platform,
        );
        if (adopted) {
          final account = accountService.current;
          final missing = platform == TokenPlatform.app
              ? (account == null || account.token.isEmpty)
              : (account == null || account.appToken.isEmpty);
          WaterNotice.success(
            missing
                ? (platform == TokenPlatform.app
                      ? '设备登录成功！接水消费、钱包与充值已可用；查看积分请再完成积分登录'
                      : '积分登录成功！积分记录已可用；接水消费与充值请再完成设备登录')
                : '登录成功！主 Token 与设备 Token 均已就绪',
            duration: Duration(seconds: missing ? 6 : 3),
          );
        } else {
          WaterNotice.warning(
            '登录成功，但账号保存失败；请稍后在账号管理中重新导入',
            duration: const Duration(seconds: 8),
          );
        }
        _navigateHome();
      } else {
        // 透出服务端原因。code 为 null 表示请求未完成或响应无法解析，
        // 此时 message 是具体的技术原因，不能一律说成验证码错误。
        // 轻提示不显示标题行：“登录异常”带有正文之外的信息，并进正文。
        final detail = result.message ?? '登录失败';
        final message = result.isSessionExpired
            ? '登录已过期，请重试'
            : result.code == null
            ? (result.message == null ? '登录异常' : '登录异常：$detail')
            : detail;
        WaterNotice.error(message, duration: const Duration(seconds: 8));
      }
    } catch (e) {
      WaterNotice.error('登录失败：$e');
    } finally {
      isLoading.value = false;
    }
  }

  /// 校验并保存用户手动输入的一条或多条 Token。
  Future<void> loginWithToken() async {
    final raw = tokenController.text.trim();
    if (raw.isEmpty) {
      WaterNotice.notice('请输入 Token');
      return;
    }

    isLoading.value = true;
    try {
      final outcome = await accountService.importInput(raw);
      if (outcome.success) {
        final lines = <String>['已导入 ${outcome.savedCount} 个账号'];
        if (outcome.notices.isNotEmpty) {
          lines.addAll(outcome.notices);
        }
        if (outcome.errors.isNotEmpty) {
          lines.add('部分行未导入：');
          lines.addAll(outcome.errors);
        }
        WaterNotice.success(
          lines.join('\n'),
          duration: Duration(seconds: outcome.errors.isEmpty ? 3 : 8),
        );
        _navigateHome();
      } else if (outcome.duplicateOnly) {
        WaterNotice.notice(
          '该 Token 已在账号列表中，请到账号管理切换账号',
          duration: const Duration(seconds: 4),
        );
      } else {
        WaterNotice.error(
          outcome.errors.isEmpty
              ? 'Token 无效或已过期，请检查后重试'
              : outcome.errors.join('\n'),
          duration: const Duration(seconds: 8),
        );
      }
    } catch (e) {
      WaterNotice.error('导入失败：$e');
    } finally {
      isLoading.value = false;
    }
  }

  /// 重置状态回到第一步
  void resetToFirstStep() {
    isSmsSent.value = false;
    captchaController.clear();
    smsCodeController.clear();
    refreshCaptcha();
  }

  void showTokenLogin() {
    isSmsSent.value = false;
    isTokenLogin.value = true;
  }

  void showPhoneLogin() {
    isTokenLogin.value = false;
  }
}
