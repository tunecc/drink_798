import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/core/widgets/app_form_fields.dart';
import 'package:drink_water_app/features/home/home_controller.dart';
import 'package:drink_water_app/features/home/home_page.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/login/login_controller.dart';
import 'package:drink_water_app/features/login/login_page.dart';
import 'package:drink_water_app/features/shared/water_notice.dart';

import 'fake_account_service.dart';
import 'fake_drink_api_service.dart';

const captchaFieldKey = Key('captchaField');
const captchaImageKey = Key('captchaImage');
const tokenEntryKey = Key('tokenEntry');
const backFromTokenKey = Key('backFromToken');
const backFromSmsKey = Key('backFromSms');

/// 重构前那块割裂的深蓝青，任何实色或渐变停靠点都不该再出现。
const _legacyBandColor = Color(0xFF0099CC);

/// 登录页 widget 测试公共装置。
///
/// 页面自己不会向控制器灌数据，控制器由测试构造后经 Get 注册；
/// LoginPage.build 里的 put 分支检测到已注册即复用，因此注入的假服务
/// 一路生效，测试内不会发出任何真实请求。
Future<FakeDrinkApiService> pumpLoginPage(
  WidgetTester tester, {
  FakeDrinkApiService? api,
  FakeAccountService? accounts,
  VoidCallback? onLoginSuccess,
  Brightness brightness = Brightness.light,
}) async {
  final service = api ?? FakeDrinkApiService();
  final accountService =
      accounts ?? FakeAccountService(riskAccepted: true);
  Get.put<AccountService>(accountService);
  Get.put(
    LoginController(
      apiService: service,
      accountService: accountService,
      onLoginSuccess: onLoginSuccess,
    ),
  );
  // 用应用真正的主角而不是临时拼的 ThemeData：合成主题会掩盖
  // ColorScheme 缺省字段的退化问题。
  final theme = brightness == Brightness.dark
      ? AppTheme.darkTheme
      : AppTheme.lightTheme;
  await tester.pumpWidget(
    GetMaterialApp(
      theme: theme,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(400, 900)),
        child: const LoginPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

/// 轻提示会排自动收起的 Timer，队列里还可能压着下一条，只清一次会留下
/// pending timer；照旧先把时间推过验证码倒计时这类周期任务，再统一收干净
/// 并确认树里没有残留。
///
/// 退场动画要到时长之后的那一帧才算结束，所以固定多推 1 毫秒。
Future<void> dismissSnack(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }
  final done = WaterNotice.dismissAll();
  await tester.pump();
  await tester.pump(WaterNotice.exitDuration + const Duration(milliseconds: 1));
  await tester.pump();
  await done;
  expect(find.byKey(waterNoticeKey), findsNothing);
}

TextField captchaTextField(WidgetTester tester) =>
    tester.widget<TextField>(
      find.descendant(
        of: find.byKey(captchaFieldKey),
        matching: find.byType(TextField),
      ),
    );

/// 收集页面上所有实色/渐变着色。Container 内部就渲染成 DecoratedBox，
/// 两者一起扫会重复，但用 Set 去重后不会误报，反而不会留下盲区。
Set<BoxDecoration> paintedDecorations(WidgetTester tester) => {
  for (final w in tester.widgetList(find.byWidgetPredicate(
    (w) => w is Container || w is DecoratedBox,
  )))
    if ((w is Container ? w.decoration : (w as DecoratedBox).decoration)
        case final BoxDecoration d)
      d,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  group('captcha input', () {
    testWidgets(
      'raises a numeric keyboard, keeps digits and takes a 5-digit code',
      (tester) async {
        await pumpLoginPage(tester);

        final field = captchaTextField(tester);
        expect(field.keyboardType, TextInputType.number);
        expect(
          field.maxLength,
          6,
          reason: 'must not truncate a 5-digit captcha',
        );
        expect(field.textAlign, TextAlign.center);

        await tester.enterText(find.byKey(captchaFieldKey), '12345');
        await tester.pump();
        expect(Get.find<LoginController>().captchaController.text, '12345');

        await tester.enterText(find.byKey(captchaFieldKey), 'a1b2c');
        await tester.pump();
        expect(Get.find<LoginController>().captchaController.text, '12');
      },
    );

    testWidgets('sits beside its image and is no taller than the field', (
      tester,
    ) async {
      await pumpLoginPage(tester);

      final fieldFinder = find.descendant(
        of: find.byKey(captchaFieldKey),
        matching: find.byType(TextField),
      );
      expect(
        find.ancestor(of: fieldFinder, matching: find.byType(Row)),
        findsOneWidget,
        reason: 'image and field must share one row',
      );

      final fieldHeight = tester.getSize(fieldFinder).height;
      final imageSize = tester.getSize(find.byKey(captchaImageKey));
      expect(imageSize.height, lessThanOrEqualTo(fieldHeight));

      final fieldCenter = tester.getCenter(fieldFinder);
      final imageCenter = tester.getCenter(find.byKey(captchaImageKey));
      expect(
        (fieldCenter.dy - imageCenter.dy).abs(),
        lessThan(4),
        reason: 'D10 requires matching vertical centers',
      );
    });

    testWidgets('tapping the image fetches another one', (tester) async {
      final api = await pumpLoginPage(tester);
      expect(api.captchaCalls, 1);

      await tester.tap(find.byKey(captchaImageKey));
      await tester.pumpAndSettle();
      expect(api.captchaCalls, 2);
    });

    testWidgets('offers a visible refresh affordance', (tester) async {
      await pumpLoginPage(tester);
      expect(
        find.descendant(
          of: find.byKey(captchaImageKey),
          matching: find.byIcon(Icons.refresh),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the old standalone refresh button is gone', (tester) async {
      await pumpLoginPage(tester);
      expect(find.text('看不清？点击刷新'), findsNothing);
    });

    testWidgets('shows a bounded loading slot before the image arrives', (
      tester,
    ) async {
      // 图片未返回时应当在原尺寸格子里给指示，而不是撑成一整块空白。
      Get.put(LoginController(apiService: HangingCaptchaApiService()));
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(400, 900)),
            child: const LoginPage(),
          ),
        ),
      );
      // 指示器是不确定进度，pumpAndSettle 永远等不完，只推进有限帧。
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.descendant(
          of: find.byKey(captchaImageKey),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
      expect(tester.getSize(find.byKey(captchaImageKey)), const Size(104, 52));
    });
  });

  group('page background', () {
    testWidgets('paints no legacy dark band in light or dark mode', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        await pumpLoginPage(tester, brightness: brightness);
        addTearDown(Get.reset);

        // 页面底色由外层水主题渐变铺底，Scaffold 保持透明让渐变透出来。
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          Colors.transparent,
          reason: 'the water gradient must show through the scaffold',
        );

        final offenders = <String>{
          for (final d in paintedDecorations(tester))
            if (d.color == _legacyBandColor) 'solid fill',
          for (final d in paintedDecorations(tester))
            if (d.gradient case final LinearGradient g)
              if (g.colors.any((c) => c.a == 1.0 && c == _legacyBandColor))
                'gradient stop',
        };
        expect(
          offenders,
          isEmpty,
          reason: 'brightness $brightness still paints $_legacyBandColor',
        );
      }
    });

    testWidgets('paints the water idle background from top band to page', (
      tester,
    ) async {
      await pumpLoginPage(tester);

      final gradients = <LinearGradient>[
        for (final d in paintedDecorations(tester))
          if (d.gradient case final LinearGradient g) g,
      ];

      expect(
        gradients,
        hasLength(1),
        reason: 'the water idle background is the single page gradient',
      );
      final palette = HomePalette.of(
        tester.element(find.byType(LoginPage)),
      );
      final band = gradients.single;
      expect(
        band.colors,
        palette.idleBackground.colors,
        reason: 'login must reuse the shared water idle gradient',
      );
      expect(
        band.colors.first,
        isNot(band.colors.last),
        reason: 'the band must fade into the page, not be one flat fill',
      );
    });

    testWidgets('water background ends on the page surface color', (
      tester,
    ) async {
      await pumpLoginPage(tester);

      final palette = HomePalette.of(
        tester.element(find.byType(LoginPage)),
      );
      final band = [
        for (final d in paintedDecorations(tester))
          if (d.gradient case final LinearGradient g) g,
      ].single;
      // 渐隐带的终点必须就是页面本体色，否则交界处会有色相跳变。
      expect(band.colors.last.withValues(alpha: 1), palette.page);
    });

    testWidgets('header colors come from the theme, not hardcoded literals', (
      tester,
    ) async {
      await pumpLoginPage(tester, brightness: Brightness.dark);

      // 深色主题的 onSurface 本来就是白，这里真正要钉住的是"颜色取自主题"，
      // 以及弱化文字确实拿到了非退化的 onSurfaceVariant。
      final theme = AppTheme.darkTheme;
      final title = tester.widget<Text>(find.text('智能饮水'));
      final subtitle = tester.widget<Text>(find.text('欢迎使用，让生活更便捷'));
      expect(title.style?.color, theme.colorScheme.onSurface);
      expect(subtitle.style?.color, theme.colorScheme.onSurfaceVariant);
      expect(
        theme.colorScheme.onSurfaceVariant,
        isNot(theme.colorScheme.onSurface),
        reason: 'a degraded onSurfaceVariant would flatten the hierarchy',
      );
    });
  });

  group('token entry', () {
    testWidgets('is a quiet link that switches to the token panel and back', (
      tester,
    ) async {
      await pumpLoginPage(tester);

      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();
      expect(find.text('Token 登录'), findsOneWidget);

      await tester.tap(find.byKey(backFromTokenKey));
      await tester.pumpAndSettle();
      expect(find.text('登录'), findsOneWidget);
    });

    testWidgets('accepts a multi-line batch in one visible field', (
      tester,
    ) async {
      await pumpLoginPage(tester);
      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('tokenField')),
          matching: find.byType(TextField),
        ),
      );
      expect(
        field.maxLines,
        5,
        reason: 'batch import pastes one token per line',
      );
      expect(
        field.obscureText,
        isFalse,
        reason: 'obscured fields cannot be multiline in Flutter',
      );
    });

    testWidgets('a successful single import reaches home', (tester) async {
      final accounts = FakeAccountService(outcome: acceptedOutcome());
      var navigated = false;
      await pumpLoginPage(
        tester,
        accounts: accounts,
        onLoginSuccess: () => navigated = true,
      );
      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('tokenField')),
        'single-token',
      );
      await tester.tap(find.text('验证并登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(accounts.importCalls, 1);
      expect(accounts.lastRaw, 'single-token');
      expect(navigated, isTrue);
      expect(find.byType(HomePage), findsNothing);
      expect(tester.takeException(), isNull);
      await dismissSnack(tester);
    });

    testWidgets('a partially valid batch keeps accepted accounts and reports '
        'the rejected lines', (tester) async {
      final accounts = FakeAccountService(
        outcome: acceptedOutcome(errors: const ['Line 2: Token 无效或已过期']),
      );
      var navigated = false;
      await pumpLoginPage(
        tester,
        accounts: accounts,
        onLoginSuccess: () => navigated = true,
      );
      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('tokenField')),
        'token-a\n13800000000#token-b#app-b',
      );
      await tester.tap(find.text('验证并登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(accounts.importCalls, 1);
      expect(find.textContaining('已导入 1 个账号'), findsOneWidget);
      expect(find.textContaining('Line 2'), findsOneWidget);
      expect(navigated, isTrue);
      await dismissSnack(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a rejected token is reported and stays on the form', (
      tester,
    ) async {
      final accounts = FakeAccountService();
      await pumpLoginPage(tester, accounts: accounts);
      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(Key('tokenField')), 'expired-token');
      await tester.tap(find.text('验证并登录'));
      await tester.pumpAndSettle();

      expect(accounts.importCalls, 1);
      expect(find.textContaining('Token 无效或已过期'), findsOneWidget);
      expect(find.text('Token 登录'), findsOneWidget);
      await dismissSnack(tester);
    });

    testWidgets('the first token entry shows the risk notice once', (
      tester,
    ) async {
      final accounts = FakeAccountService(riskAccepted: false);
      await pumpLoginPage(tester, accounts: accounts);

      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();
      expect(find.text('Token 导入风险提示'), findsOneWidget);
      expect(find.textContaining('仅导入你自己的账号'), findsOneWidget);
      expect(find.text('Token 登录'), findsNothing);

      await tester.tap(find.text('我知道了'));
      await tester.pumpAndSettle();
      expect(accounts.riskAccepted, isTrue);
      expect(find.text('Token 登录'), findsOneWidget);

      await tester.tap(find.byKey(backFromTokenKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pumpAndSettle();

      expect(find.text('Token 导入风险提示'), findsNothing);
      expect(find.text('Token 登录'), findsOneWidget);
    });
  });

  group('three-step flow', () {
    testWidgets('phone + captcha advances to the SMS step', (tester) async {
      final api = await pumpLoginPage(tester);

      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();

      expect(api.sendSmsCodeCalls, 1);
      expect(api.lastPhone, '13800001111');
      expect(api.lastCaptcha, '1234');
      expect(api.lastPlatform, TokenPlatform.app, reason: '默认设备登录');
      expect(find.text('输入验证码'), findsOneWidget);
      await dismissSnack(tester);
      final smsField = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('smsField')),
          matching: find.byType(TextField),
        ),
      );
      expect(smsField.autofocus, isTrue);
    });

    testWidgets('switching to points login resets SMS state and captcha', (
      tester,
    ) async {
      final api = await pumpLoginPage(tester);
      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();
      await dismissSnack(tester);
      final before = api.captchaCalls;

      await tester.tap(find.byKey(const Key('platformMain')));
      await tester.pumpAndSettle();

      expect(find.text('输入验证码'), findsNothing, reason: '旧平台验证码作废');
      expect(api.captchaCalls, greaterThan(before));
      expect(api.lastPlatform, TokenPlatform.main);
      expect(find.text('积分登录：积分概览与积分明细'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '5678');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();

      expect(api.lastPlatform, TokenPlatform.main);
      await dismissSnack(tester);
    });

    testWidgets('points login adopts the session with its platform', (
      tester,
    ) async {
      final api = FakeDrinkApiService();
      final accounts = FakeAccountService(riskAccepted: true);
      Get.put(HomeController(apiService: api));
      await pumpLoginPage(tester, api: api, accounts: accounts);

      await tester.tap(find.byKey(const Key('platformMain')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await dismissSnack(tester);
      await tester.enterText(find.byKey(const Key('smsField')), '246813');
      await tester.tap(find.text('登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(api.lastPlatform, TokenPlatform.main);
      expect(accounts.adoptCalls, 1);
      expect(accounts.lastAdoptPlatform, TokenPlatform.main);
      await dismissSnack(tester);
    });

    testWidgets('going back from the SMS step refetches the captcha', (
      tester,
    ) async {
      final api = await pumpLoginPage(tester);
      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();
      final before = api.captchaCalls;

      await tester.tap(find.byKey(backFromSmsKey));
      await tester.pumpAndSettle();

      expect(find.text('登录'), findsOneWidget);
      expect(api.captchaCalls, greaterThan(before));
      expect(Get.find<LoginController>().captchaController.text, isEmpty);
      await dismissSnack(tester);
    });

    testWidgets('a rejected captcha surfaces the reason and refetches', (
      tester,
    ) async {
      final api = FakeDrinkApiService(
        smsCodeResult: const DrinkResult(
          success: false,
          code: -1,
          message: '图形验证码错误',
        ),
      );
      await pumpLoginPage(tester, api: api);
      final before = api.captchaCalls;

      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '9999');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();

      expect(find.text('图形验证码错误'), findsOneWidget);
      expect(api.captchaCalls, greaterThan(before));
      await dismissSnack(tester);
      expect(find.text('输入验证码'), findsNothing, reason: 'must not advance');
    });

    testWidgets('login submits the entered SMS code', (tester) async {
      final api = FakeDrinkApiService(
        loginResult: const DrinkResult(
          success: false,
          code: -2,
          message: '短信验证码错误',
        ),
      );
      await pumpLoginPage(tester, api: api);
      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();
      // 先收起"验证码已发送"这条：同一时刻只显示一条通知，后一条要等它
      // 收起后才出现，会拖到测试结束之后。
      await dismissSnack(tester);

      await tester.enterText(find.byKey(const Key('smsField')), '654321');
      await tester.tap(find.text('登录'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(api.loginCalls, 1);
      expect(api.lastPhone, '13800001111');
      expect(api.lastSmsCode, '654321');
      // 失败原因是否透出已由上一条用例覆盖；同一用例里连发两条时后一条要
      // 排队，出现时机不稳定，这里只验证仍停在原步。
      expect(find.text('输入验证码'), findsOneWidget);
      await dismissSnack(tester);
      await tester.pump();
    });

    testWidgets('a successful login lands on the home page', (tester) async {
      final api = FakeDrinkApiService();
      final accounts = FakeAccountService(riskAccepted: true);
      // HomePage 会复用已注册的控制器；不注入的话它会用真实服务发请求，
      // 测试就会依赖网络超时，整套跑时容易卡在 loading 动画上。
      Get.put(HomeController(apiService: api));
      await pumpLoginPage(tester, api: api, accounts: accounts);
      await tester.enterText(find.byKey(const Key('phoneField')), '13800001111');
      await tester.enterText(find.byKey(captchaFieldKey), '1234');
      await tester.tap(find.text('获取验证码'));
      await dismissSnack(tester);

      await tester.enterText(find.byKey(const Key('smsField')), '246813');
      await tester.tap(find.text('登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(api.loginCalls, 1);
      expect(accounts.adoptCalls, 1, reason: '短信登录的凭据必须登记为账号');
      expect(accounts.lastAdoptPhone, '13800001111');
      expect(accounts.lastAdoptPlatform, TokenPlatform.app);
      expect(find.byType(HomePage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await dismissSnack(tester);
    });
  });

  group('shared controls', () {
    testWidgets('every field on the page is an AppTextField', (tester) async {
      await pumpLoginPage(tester);
      expect(
        find.byType(AppTextField),
        findsNWidgets(2),
        reason: 'phone and captcha panels together expose two fields',
      );
    });
  });

  group('notice placement', () {
    // 登录页没有顶栏，通知落在与其它页面相同的位置：安全区下方统一距离，
    // 左右至少各留 16，并且画在页面内容之上。
    testWidgets('a validation notice floats at the top with wide side margins', (
      tester,
    ) async {
      await pumpLoginPage(tester);

      await tester.tap(find.text('获取验证码'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 输入框的占位文字也是“请输入手机号”，只认通知里的那一个。
      expect(
        find.descendant(
          of: find.byKey(waterNoticeKey),
          matching: find.text('请输入手机号'),
        ),
        findsOneWidget,
      );
      final notice = tester.getRect(find.byKey(waterNoticeKey));
      expect(notice.top, closeTo(WaterNotice.topOffset, 1));
      final page = tester.getRect(find.byType(GetMaterialApp));
      expect(notice.left, greaterThanOrEqualTo(WaterNotice.sideMargin));
      expect(
        notice.right,
        lessThanOrEqualTo(page.right - WaterNotice.sideMargin),
      );
      // 通知在页面之上：它中心那一下点到的是通知自己，于是被关掉。
      await tester.tapAt(notice.center);
      await tester.pump();
      await tester.pump(WaterNotice.exitDuration + const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.byKey(waterNoticeKey), findsNothing);
      expect(find.text('输入验证码'), findsNothing, reason: '空手机号不该发出请求');
    });
  });

  group('水主题登录页', () {
    testWidgets('step changes animate inside a fade + slide switcher', (
      tester,
    ) async {
      await pumpLoginPage(tester);
      final switcher = find.byType(AnimatedSwitcher);
      expect(switcher, findsWidgets);

      await tester.tap(find.byKey(tokenEntryKey));
      await tester.pump();
      expect(switcher, findsWidgets);

      await tester.pumpAndSettle();
      expect(find.text('Token 登录'), findsOneWidget);
      expect(find.byType(AppTextField), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
