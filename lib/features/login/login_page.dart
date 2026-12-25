import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/theme/water_motion.dart';
import '../../core/widgets/app_form_fields.dart';
import '../home/home_palette.dart';
import '../shared/water_dialog.dart';
import '../shared/water_motion.dart';
import '../shared/water_ui.dart';
import 'login_controller.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.onLoginSuccess});

  /// 从账号管理发起登录时，用它把成功结果交回原页面；
  /// 首次登录仍沿用全局控制器默认跳转首页。
  final VoidCallback? onLoginSuccess;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  LoginController? _ownedController;

  LoginController get _controller {
    if (widget.onLoginSuccess != null) {
      return _ownedController ??= LoginController(
        onLoginSuccess: widget.onLoginSuccess,
      );
    }
    // build 可能被反复调用，控制器只在首次注册时创建。
    return Get.isRegistered<LoginController>()
        ? Get.find<LoginController>()
        : Get.put(LoginController());
  }

  @override
  void dispose() {
    // 带回调的登录页自己持有控制器，不留在 Get 的单例表里污染后续登录。
    _ownedController?.onClose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final p = HomePalette.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.idleBackground),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              const _LoginHeader(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: WaterCard(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: _LoginFormPanel(controller: controller),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 顶部标题区，压在渐隐带上，因此颜色必须走主题而不是硬编码白色。
class _LoginHeader extends StatelessWidget {
  const _LoginHeader();

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.tint,
              borderRadius: BorderRadius.circular(HomeT.radiusTile),
            ),
            child: Icon(
              Icons.water_drop_rounded,
              color: p.brandInk,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '智能饮水',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  '欢迎使用，让生活更便捷',
                  style: TextStyle(
                    fontSize: 14,
                    color: p.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 三步流程的面板切换。控制器由参数传入而不是内部 Get.find，
/// widget 测试因此不必依赖服务定位器的注册语义（见 design.md D9）。
class _LoginFormPanel extends StatelessWidget {
  const _LoginFormPanel({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) {
    final reduce = WaterMotion.reduceMotionOf(context);
    return Obx(() {
      final String step;
      final Widget form;
      if (controller.isTokenLogin.value) {
        step = 'token';
        form = _TokenForm(controller: controller);
      } else if (controller.isSmsSent.value) {
        step = 'sms';
        form = _SmsCodeForm(controller: controller);
      } else {
        step = 'phone';
        form = _PhoneForm(controller: controller);
      }
      return AnimatedSwitcher(
        duration: reduce ? Duration.zero : WaterMotion.normal,
        switchInCurve: WaterMotion.enter,
        switchOutCurve: WaterMotion.exit,
        transitionBuilder: (child, animation) {
          if (reduce) return child;
          final offset = Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topLeft,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        child: KeyedSubtree(key: ValueKey(step), child: form),
      );
    });
  }
}

class _PhoneForm extends StatelessWidget {
  const _PhoneForm({required this.controller});

  final LoginController controller;

  /// Token 等同于账号密码，首次进入导入面板前展示一次风险提示。
  Future<void> _openTokenLogin(BuildContext context) async {
    final accounts = controller.accountService;
    if (!await accounts.isRiskNoticeAccepted()) {
      if (!context.mounted) return;
      final accepted = await showWaterDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final p = HomePalette.of(dialogContext);
          return WaterDialog(
            title: 'Token 导入风险提示',
            content: Text(
              'Token 等同于账号密码，请仅导入你自己的账号。\n'
              'Token 仅保存在本机，不会上传到其他服务器。\n'
              '请勿在公共设备上保存 Token。',
              style: waterDialogBodyStyle(p),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                style: waterDialogPrimaryTextStyle(p),
                child: const Text('取消'),
              ),
              FilledButton(
                style: waterDialogFilledStyle(p),
                onPressed: () {
                  WaterHaptics.success();
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('我知道了'),
              ),
            ],
          );
        },
      );
      if (accepted != true) return;
      await accounts.acceptRiskNotice();
    }
    if (!context.mounted) return;
    controller.showTokenLogin();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '登录',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '先选择登录平台，再获取短信验证码',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        _PlatformSelector(controller: controller),
        const SizedBox(height: 20),
        AppTextField(
          key: const Key('phoneField'),
          controller: controller.phoneController,
          label: '手机号',
          hintText: '请输入手机号',
          keyboardType: TextInputType.phone,
          maxLength: 11,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        _CaptchaRow(controller: controller),
        const SizedBox(height: 24),
        Obx(
          () => AppPrimaryButton(
            onPressed: controller.sendSmsCode,
            loading: controller.isSendingSms.value,
            child: const Text('获取验证码'),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            key: const Key('tokenEntry'),
            onPressed: () => _openTokenLogin(context),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurfaceVariant,
              textStyle: theme.textTheme.bodySmall,
            ),
            child: const Text('使用已有 Token 登录'),
          ),
        ),
      ],
    );
  }
}

/// 图形验证码：输入框与图片同行，图片高度由输入框约束，点击即换图。
class _CaptchaRow extends StatelessWidget {
  const _CaptchaRow({required this.controller});

  final LoginController controller;

  static const _imageWidth = 104.0;
  static const _imageHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppFieldLabel('图形验证码'),
        const SizedBox(height: AppTextField.labelGap),
        Row(
          // 居中对齐让图片与输入框的中线严格重合（design.md D10），
          // 用 end 对齐时这个结论依赖字体度量，换字体就会悄悄偏移。
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: AppTextField(
                key: const Key('captchaField'),
                controller: controller.captchaController,
                hintText: '请输入验证码',
                keyboardType: TextInputType.number,
                // 官方验证码以 5 位数字为主，这里保留 6 位余量，不做截断。
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 4,
                ),
              ),
            ),
            const SizedBox(width: 12),
            WaterPressable(
              child: GestureDetector(
                key: const Key('captchaImage'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  WaterHaptics.light();
                  controller.refreshCaptcha();
                },
                child: Container(
                  width: _imageWidth,
                  height: _imageHeight,
                  decoration: BoxDecoration(
                    color: p.page,
                    borderRadius: BorderRadius.circular(
                      AppTextField.cornerRadius,
                    ),
                    border: Border.all(color: p.hairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Center(
                        child: Obx(() {
                          final image = controller.captchaImage.value;
                          if (image == null || image.isEmpty) {
                            return SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.brandInk,
                              ),
                            );
                          }
                          return Image.memory(image, fit: BoxFit.contain);
                        }),
                      ),
                      Positioned(
                        right: 2,
                        bottom: 2,
                        child: Icon(
                          Icons.refresh,
                          size: 14,
                          color: p.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SmsCodeForm extends StatelessWidget {
  const _SmsCodeForm({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BackButton(
          key: const Key('backFromSms'),
          onPressed: controller.resetToFirstStep,
        ),
        const SizedBox(height: 16),
        _PlatformSelector(controller: controller),
        const SizedBox(height: 20),
        Text(
          '输入验证码',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '验证码已发送至 ${controller.phoneController.text}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        AppTextField(
          key: const Key('smsField'),
          controller: controller.smsCodeController,
          label: '短信验证码',
          hintText: '______',
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.done,
          textAlign: TextAlign.center,
          textStyle: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 8,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '没有收到？',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: controller.resetToFirstStep,
              child: const Text('重新获取'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Obx(
          () => AppPrimaryButton(
            onPressed: controller.login,
            loading: controller.isLoading.value,
            child: const Text('登录'),
          ),
        ),
      ],
    );
  }
}

class _TokenForm extends StatelessWidget {
  const _TokenForm({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BackButton(
          key: const Key('backFromToken'),
          onPressed: controller.showPhoneLogin,
        ),
        const SizedBox(height: 16),
        Text(
          'Token 登录',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '粘贴 Token，每行一个账号；也支持 手机号#主Token#应用Token，会自动识别平台。',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        // 批量导入要能核对每一行，这里不再遮挡；已保存的 Token 在账号列表里掩码显示。
        AppTextField(
          key: const Key('tokenField'),
          controller: controller.tokenController,
          label: 'Token',
          hintText: '每行一个 Token',
          maxLines: 5,
          prefixIcon: Icons.key_rounded,
        ),
        const SizedBox(height: 8),
        Text(
          'Token 仅保存在本机，用于访问你的饮水设备。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Obx(
          () => AppPrimaryButton(
            onPressed: controller.loginWithToken,
            loading: controller.isLoading.value,
            child: const Text('验证并登录'),
          ),
        ),
      ],
    );
  }
}

/// 设备登录与积分登录使用不同的请求头、签名和 token 槽位，必须先选定。
class _PlatformSelector extends StatelessWidget {
  const _PlatformSelector({required this.controller});

  final LoginController controller;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    ChoiceChip chip({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) => ChoiceChip(
      key: key,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? p.brandInk : p.inkSecondary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: p.page,
      selectedColor: p.tint,
      side: BorderSide(color: selected ? p.brandInk : p.hairline, width: 1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
      onSelected: (_) {
        WaterHaptics.selection();
        onTap();
      },
    );

    return Obx(() {
      final platform = controller.loginPlatform.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppFieldLabel('登录平台'),
          const SizedBox(height: AppTextField.labelGap),
          Row(
            children: [
              Expanded(
                child: chip(
                  key: const Key('platformApp'),
                  label: '设备登录',
                  selected: platform == TokenPlatform.app,
                  onTap: () => controller.selectPlatform(TokenPlatform.app),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: chip(
                  key: const Key('platformMain'),
                  label: '积分登录',
                  selected: platform == TokenPlatform.main,
                  onTap: () => controller.selectPlatform(TokenPlatform.main),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            platform == TokenPlatform.app
                ? '设备登录：接水消费、钱包、充值、兑换'
                : '积分登录：积分概览与积分明细',
            style: TextStyle(
              fontSize: 12,
              color: p.inkSecondary,
              height: 1.4,
            ),
          ),
        ],
      );
    });
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return IconButton(
      onPressed: () {
        WaterHaptics.light();
        onPressed();
      },
      style: IconButton.styleFrom(
        backgroundColor: p.tint,
        foregroundColor: p.brandInk,
      ),
      icon: const Icon(Icons.arrow_back_rounded),
    );
  }
}
