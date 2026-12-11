import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../features/home/home_controller.dart';
import '../features/home/home_page.dart';
import '../features/login/login_controller.dart';
import '../features/login/login_page.dart';
import 'services/account_service.dart';

/// 全局应用控制器
class AppController extends GetxController {
  static AppController get to => Get.find();

  AppController({
    AccountService? accountService,
    VoidCallback? onOpenHome,
    VoidCallback? onOpenLogin,
  }) : _accountService =
           accountService ??
           (Get.isRegistered<AccountService>()
               ? Get.find<AccountService>()
               : AccountService()),
       _openHome = onOpenHome ?? (() => Get.offAll(() => const HomePage())),
       _openLogin = onOpenLogin ?? (() => Get.offAll(() => const LoginPage()));

  final AccountService _accountService;
  final VoidCallback _openHome;
  final VoidCallback _openLogin;

  // 登录状态
  final RxBool isLoggedIn = false.obs;

  // 加载状态
  final RxBool isLoading = false.obs;

  /// 检查登录状态并返回结果
  Future<bool> checkAndGetLoginStatus() async {
    isLoading.value = true;
    try {
      await _accountService.initialize();
      isLoggedIn.value = _accountService.current != null;
      return isLoggedIn.value;
    } finally {
      isLoading.value = false;
    }
  }

  /// 切换当前账号并重建首页，避免上一账号的异步结果串到新会话。
  Future<bool> switchAccount(String id) async {
    if (!await _accountService.switchTo(id)) return false;
    isLoggedIn.value = true;
    Get.delete<HomeController>();
    _openHome();
    return true;
  }

  /// 登出：清空当前会话但保留账号列表。
  Future<void> logout() async {
    // clearCurrent 会同时清掉凭证和旧 token 镜像，无需再走 API 登出。
    await _accountService.clearCurrent();
    isLoggedIn.value = false;
    // 首页控制器同样要删掉：Get.put 不随路由销毁，重新登录会复用旧账号的
    // 设备列表、接水状态和定时器，且不会重新加载新账号的数据。
    Get.delete<HomeController>();
    // 登录页控制器是单例注册，重复 put 不会覆盖；不显式删除的话，
    // 下次进入登录页会沿用上次残留的 isSmsSent/isTokenLogin 而停在错误步骤。
    Get.delete<LoginController>();
    _openLogin();
  }
}
