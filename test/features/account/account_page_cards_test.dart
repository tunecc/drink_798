import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drink_water_app/core/app_controller.dart';
import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/models/account_balance.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/account/account_controller.dart';
import 'package:drink_water_app/features/account/account_page.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/shared/water_notice.dart';

class _FakeAccountApi extends DrinkApiService {
  _FakeAccountApi() : super.test();

  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<List<Map<String, dynamic>>> getDeviceList() async => [];

  @override
  Future<AccountBalance?> accountBalance({
    String? mainToken,
    String? appToken,
  }) async => null;
}

/// 按主 Token 返回余额，并可用 [hold] 卡住某个账号的请求以观察加载态。
class _BalanceFakeApi extends DrinkApiService {
  _BalanceFakeApi(this.values) : super.test();

  final Map<String, AccountBalance?> values;
  final List<String> calls = [];
  final Map<String, Completer<AccountBalance?>> _gates = {};

  void hold(String token) => _gates[token] = Completer<AccountBalance?>();

  void release(String token, AccountBalance? balance) {
    _gates.remove(token)?.complete(balance);
  }

  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<List<Map<String, dynamic>>> getDeviceList() async => [];

  @override
  Future<AccountBalance?> accountBalance({
    String? mainToken,
    String? appToken,
  }) async {
    final key = mainToken ?? appToken ?? '';
    calls.add(key);
    final gate = _gates[key];
    if (gate != null) return gate.future;
    return values[key];
  }
}

const _fakeLoginSuccessKey = Key('fakeLoginSuccess');
const _openAccountKey = Key('openAccountPage');

Account _account({
  required String id,
  String name = '',
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: 'uid-$id',
    eid: 'eid-$id',
    phone: '1380000000$id',
    name: name,
    token: 'token-$id',
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

Future<AccountStore> _storeWith(
  List<Account> accounts,
  String? currentId,
) async {
  final store = AccountStore();
  await store.load();
  if (accounts.isNotEmpty) {
    await store.replaceAll(accounts, currentId: currentId);
  }
  return store;
}

Future<AccountController> _pumpAccountPage(
  WidgetTester tester, {
  required AccountService service,
  Widget Function(VoidCallback onSuccess)? loginPageBuilder,
  Brightness brightness = Brightness.light,
  Size size = const Size(400, 900),
  double textScale = 1.0,
  bool settle = true,
}) async {
  final app = AppController(
    accountService: service,
    onOpenHome: () {},
    onOpenLogin: () {},
  );
  final controller = Get.put(
    AccountController(accountService: service, appController: app),
  );
  await tester.pumpWidget(
    GetMaterialApp(
      theme: brightness == Brightness.dark
          ? AppTheme.darkTheme
          : AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: AccountPage(loginPageBuilder: loginPageBuilder),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return controller;
}

double _luminance(Color color) {
  double channel(double value) {
    final v = value / 255.0;
    return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) * ((v + 0.055) / 1.055) * ((v + 0.055) / 1.055);
  }

  return 0.2126 * channel(color.r * 255) +
      0.7152 * channel(color.g * 255) +
      0.0722 * channel(color.b * 255);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _fakeLoginPage(VoidCallback onSuccess) {
  return Scaffold(
    body: Center(
      child: FilledButton(
        key: _fakeLoginSuccessKey,
        onPressed: onSuccess,
        child: const Text('模拟登录成功'),
      ),
    ),
  );
}

Future<void> _pumpTwoAccounts(
  WidgetTester tester,
  Brightness brightness, {
  Size size = const Size(400, 900),
  double textScale = 1.0,
}) async {
  final store = await _storeWith([
    _account(id: 'a1', name: 'Alice'),
    _account(id: 'b1', name: 'Bob', status: AccountStatus.expired),
  ], 'a1');
  final service = AccountService(store: store, apiService: _FakeAccountApi());
  await service.initialize();
  await _pumpAccountPage(
    tester,
    service: service,
    brightness: brightness,
    size: size,
    textScale: textScale,
  );
}

void _expectAccountPageTextContrast(WidgetTester tester) {
  void expectContrast(Color foreground, Color background, String label) {
    expect(
      _contrast(foreground, background),
      greaterThanOrEqualTo(4.5),
      reason: label,
    );
  }

  final addCard = tester.widget<Container>(find.byKey(accountAddCardKey));
  final addCardColor = (addCard.decoration as BoxDecoration).color!;

  final phone = tester.widget<FilledButton>(find.byKey(accountPhoneAddKey));
  final phoneStyle = phone.style!;
  expectContrast(
    phoneStyle.foregroundColor!.resolve({})!,
    phoneStyle.backgroundColor!.resolve({})!,
    '手机号登录按钮',
  );

  final import = tester.widget<OutlinedButton>(
    find.byKey(accountImportButtonKey),
  );
  expectContrast(
    import.style!.foregroundColor!.resolve({})!,
    addCardColor,
    '导入 Token 按钮',
  );

  void expectBadge(Key key, Color surface, String label) {
    final badge = tester.widget<Container>(find.byKey(key));
    final tint = (badge.decoration as BoxDecoration).color!;
    final background = Color.alphaBlend(tint, surface);
    final text = tester.widget<Text>(
      find.descendant(of: find.byKey(key), matching: find.byType(Text)),
    );
    expectContrast(text.style!.color!, background, label);
  }

  final currentSurface =
      tester.widget<Material>(find.byKey(accountTileKey('a1'))).color!;
  final expiredSurface =
      tester.widget<Material>(find.byKey(accountTileKey('b1'))).color!;

  expectBadge(accountCurrentBadgeKey('a1'), currentSurface, '当前徽章');
  expectBadge(accountStatusKey('a1'), currentSurface, '有效徽章');
  expectBadge(accountStatusKey('b1'), expiredSurface, '过期徽章');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  testWidgets('top add card exposes both add methods', (tester) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
    ], 'a1');
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(tester, service: service);

    expect(find.byKey(accountAddCardKey), findsOneWidget);
    expect(find.byKey(accountPhoneAddKey), findsOneWidget);
    expect(find.byKey(accountImportButtonKey), findsOneWidget);
    expect(find.text('手机号登录'), findsOneWidget);
    expect(find.text('导入 Token'), findsOneWidget);
  });

  testWidgets('empty state keeps both add methods visible', (tester) async {
    final store = await _storeWith([], null);
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(tester, service: service);

    expect(find.byKey(accountEmptyKey), findsOneWidget);
    expect(find.text('还没有账号'), findsOneWidget);
    expect(find.byKey(accountPhoneAddKey), findsOneWidget);
    expect(find.byKey(accountImportButtonKey), findsOneWidget);
  });

  testWidgets('each account has a bordered card and the current one stands out', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
      _account(id: 'b1', name: 'Bob', status: AccountStatus.expired),
    ], 'a1');
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(tester, service: service);

    final current = tester.widget<Material>(find.byKey(accountTileKey('a1')));
    final other = tester.widget<Material>(find.byKey(accountTileKey('b1')));
    final currentShape = current.shape! as RoundedRectangleBorder;
    final otherShape = other.shape! as RoundedRectangleBorder;

    expect(currentShape.borderRadius, isNot(BorderRadius.zero));
    expect(currentShape.side.width, greaterThan(0));
    expect(otherShape.side.width, greaterThan(0));
    expect(current.color, isNot(other.color), reason: '当前账号没有高亮');
    expect(
      find.descendant(
        of: find.byKey(accountTileKey('b1')),
        matching: find.text('已过期'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('page sits on the home palette with a custom back header', (
    tester,
  ) async {
    await _pumpTwoAccounts(tester, Brightness.light);

    final scaffold = tester.widget<Scaffold>(find.byKey(accountPageKey));
    expect(scaffold.backgroundColor, HomeT.pageLight);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(accountBackKey), findsOneWidget);
    expect(find.text('账号管理'), findsOneWidget);
  });

  testWidgets('the custom back header returns to the previous page', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
    ], 'a1');
    final service = AccountService(store: store, apiService: _FakeAccountApi());
    await service.initialize();
    final app = AppController(
      accountService: service,
      onOpenHome: () {},
      onOpenLogin: () {},
    );
    Get.put(AccountController(accountService: service, appController: app));
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: _openAccountKey,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountPage()),
                ),
                child: const Text('打开账号页'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(_openAccountKey));
    await tester.pumpAndSettle();
    expect(find.byKey(accountPageKey), findsOneWidget);

    await tester.tap(find.byKey(accountBackKey));
    await tester.pumpAndSettle();
    expect(find.byKey(accountPageKey), findsNothing);
  });

  testWidgets('tiles show a tinted initial avatar and tinted action buttons', (
    tester,
  ) async {
    await _pumpTwoAccounts(tester, Brightness.light);

    final avatar = tester.widget<Container>(find.byKey(accountAvatarKey('a1')));
    final decoration = avatar.decoration! as BoxDecoration;
    expect(decoration.color, HomeT.tintLight);
    expect(decoration.shape, BoxShape.circle);
    expect(
      find.descendant(
        of: find.byKey(accountAvatarKey('a1')),
        matching: find.text('A'),
      ),
      findsOneWidget,
    );

    for (final key in [
      accountCopyKey('a1'),
      accountRenameKey('a1'),
      accountRecheckKey('a1'),
      accountDeleteKey('a1'),
    ]) {
      final button = tester.widget<IconButton>(find.byKey(key));
      expect(button.style?.backgroundColor?.resolve({}), HomeT.tintLight);
    }
    final delete = tester.widget<IconButton>(
      find.byKey(accountDeleteKey('a1')),
    );
    expect(
      delete.style?.foregroundColor?.resolve({}),
      HomeT.destructiveLight,
    );
  });

  testWidgets('page fits a 320x568 screen at textScale 1.3', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpTwoAccounts(
      tester,
      Brightness.light,
      size: const Size(320, 568),
      textScale: 1.3,
    );

    expect(find.byKey(accountTileKey('a1')), findsOneWidget);
    expect(find.byKey(accountTileKey('b1')), findsOneWidget);
    expect(tester.takeException(), isNull, reason: '小屏大字号溢出');
  });

  testWidgets('dark mode cards keep a visible border and readable text', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
    ], 'a1');
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(
      tester,
      service: service,
      brightness: Brightness.dark,
    );

    final theme = Theme.of(tester.element(find.byKey(accountPageKey)));
    final scaffold = tester.widget<Scaffold>(find.byKey(accountPageKey));
    expect(scaffold.backgroundColor, HomeT.pageDark);
    final material = tester.widget<Material>(find.byKey(accountTileKey('a1')));
    final shape = material.shape! as RoundedRectangleBorder;
    expect(material.color, isNot(theme.scaffoldBackgroundColor));
    expect(shape.side.width, greaterThan(0));
    expect(shape.side.color.a, greaterThan(0));

    final title = tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(accountTileKey('a1')),
            matching: find.text('Alice'),
          ),
        )
        .style!
        .color!;
    final masked = tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(accountMainTokenKey('a1')),
            matching: find.byType(Text),
          ),
        )
        .style!
        .color!;
    expect(_contrast(title, material.color!), greaterThanOrEqualTo(4.5));
    expect(_contrast(masked, material.color!), greaterThanOrEqualTo(4.5));
  });

  testWidgets('light add actions and badges clear the 4.5 text floor', (
    tester,
  ) async {
    await _pumpTwoAccounts(tester, Brightness.light);
    _expectAccountPageTextContrast(tester);
  });

  testWidgets('dark add actions and badges clear the 4.5 text floor', (
    tester,
  ) async {
    await _pumpTwoAccounts(tester, Brightness.dark);
    _expectAccountPageTextContrast(tester);
  });

  testWidgets('phone login success returns to the account list and refreshes', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
    ], 'a1');
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(
      tester,
      service: service,
      loginPageBuilder: (onSuccess) {
        return Scaffold(
          body: Center(
            child: FilledButton(
              key: _fakeLoginSuccessKey,
              onPressed: () async {
                // 真实短信登录成功会先弹“登录成功”轻提示，再走回调。账号页
                // 用 Get.close(1) 而不是 Get.back() 返回，这里在提示还显示着
                // 的时候触发回调，确认回到账号页不依赖提示是否已经收起。
                WaterNotice.success('登录成功');
                await store.replaceAll([
                  _account(id: 'a1', name: 'Alice'),
                  _account(id: 'a2', name: 'Carol'),
                ], currentId: 'a2');
                onSuccess();
              },
              child: const Text('模拟登录成功'),
            ),
          ),
        );
      },
    );

    await tester.tap(find.byKey(accountPhoneAddKey));
    await tester.pumpAndSettle();
    expect(find.byKey(_fakeLoginSuccessKey), findsOneWidget);

    await tester.tap(find.byKey(_fakeLoginSuccessKey));
    await tester.pumpAndSettle();

    expect(find.byKey(accountPageKey), findsOneWidget);
    expect(find.byKey(accountTileKey('a2')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(accountTileKey('a2')),
        matching: find.text('当前'),
      ),
      findsOneWidget,
    );
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 900));
    }
  });

  testWidgets('leaving phone login without success keeps the list unchanged', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
    ], 'a1');
    final service = AccountService(
      store: store,
      apiService: _FakeAccountApi(),
    );
    await service.initialize();
    await _pumpAccountPage(
      tester,
      service: service,
      loginPageBuilder: _fakeLoginPage,
    );

    await tester.tap(find.byKey(accountPhoneAddKey));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byKey(accountTileKey('a1')), findsOneWidget);
    expect(find.byKey(accountTileKey('a2')), findsNothing);
    expect(service.currentAccountId, 'a1');
  });

  testWidgets('each card shows its own wallet balance and score', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
      _account(id: 'b1', name: 'Bob', status: AccountStatus.expired),
    ], 'a1');
    final api = _BalanceFakeApi({
      'token-a1': const AccountBalance(walletYuan: 8.5, score: 1234),
      'token-b1': const AccountBalance(walletYuan: 12, score: 2000),
    });
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    await _pumpAccountPage(tester, service: service);

    Finder inTile(String id, String text) => find.descendant(
      of: find.byKey(accountTileKey(id)),
      matching: find.text(text),
    );

    expect(find.byKey(accountBalanceStripKey('a1')), findsOneWidget);
    expect(find.byKey(accountBalanceStripKey('b1')), findsOneWidget);
    expect(inTile('a1', '钱包余额'), findsOneWidget);
    expect(inTile('a1', '积分'), findsOneWidget);
    expect(inTile('a1', '¥8.50'), findsOneWidget);
    expect(inTile('a1', '1,234'), findsOneWidget);
    expect(inTile('a1', '≈¥1.23'), findsOneWidget);
    expect(inTile('b1', '¥12.00'), findsOneWidget);
    expect(inTile('b1', '2,000'), findsOneWidget);
    expect(inTile('b1', '≈¥2.00'), findsOneWidget);
    expect(inTile('a1', '¥12.00'), findsNothing, reason: '账号之间串用了余额');
    expect(api.calls.toSet(), {'token-a1', 'token-b1'});
  });

  testWidgets(
    'an account card shows a loading spinner until its balance arrives',
    (tester) async {
      final store = await _storeWith([
        _account(id: 'a1', name: 'Alice'),
      ], 'a1');
      final api = _BalanceFakeApi({
        'token-a1': const AccountBalance(walletYuan: 3.2, score: 500),
      });
      api.hold('token-a1');
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      await _pumpAccountPage(tester, service: service, settle: false);
      await tester.pump();

      expect(find.byKey(accountBalanceLoadingKey('a1')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(accountWalletBalanceKey('a1'))).data,
        '--',
      );

      api.release(
        'token-a1',
        const AccountBalance(walletYuan: 3.2, score: 500),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(accountBalanceLoadingKey('a1')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(accountWalletBalanceKey('a1'))).data,
        '¥3.20',
      );
      expect(
        tester.widget<Text>(find.byKey(accountScoreBalanceKey('a1'))).data,
        '500',
      );
    },
  );

  testWidgets('a failed account only blanks its own metrics', (tester) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
      _account(id: 'b1', name: 'Bob'),
    ], 'a1');
    final api = _BalanceFakeApi({
      'token-a1': const AccountBalance(walletYuan: 8.5, score: 1234),
      'token-b1': null,
    });
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    await _pumpAccountPage(tester, service: service);

    expect(
      tester.widget<Text>(find.byKey(accountWalletBalanceKey('a1'))).data,
      '¥8.50',
    );
    expect(
      tester.widget<Text>(find.byKey(accountWalletBalanceKey('b1'))).data,
      '--',
    );
    expect(
      tester.widget<Text>(find.byKey(accountScoreBalanceKey('b1'))).data,
      '--',
    );
    expect(find.byKey(accountBalanceLoadingKey('b1')), findsNothing);
  });

  testWidgets('refreshBalance updates the requested card only', (
    tester,
  ) async {
    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
      _account(id: 'b1', name: 'Bob'),
    ], 'a1');
    final api = _BalanceFakeApi({
      'token-a1': const AccountBalance(walletYuan: 8.5, score: 1234),
      'token-b1': const AccountBalance(walletYuan: 12, score: 2000),
    });
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    final controller = await _pumpAccountPage(tester, service: service);

    api.values['token-a1'] = const AccountBalance(
      walletYuan: 99.9,
      score: 4321,
    );
    await controller.refreshBalance('a1');
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(accountWalletBalanceKey('a1'))).data,
      '¥99.90',
    );
    expect(
      tester.widget<Text>(find.byKey(accountScoreBalanceKey('a1'))).data,
      '4,321',
    );
    expect(
      tester.widget<Text>(find.byKey(accountWalletBalanceKey('b1'))).data,
      '¥12.00',
      reason: '刷新一个账号不应改动另一个账号',
    );
    expect(
      tester.widget<Text>(find.byKey(accountScoreBalanceKey('b1'))).data,
      '2,000',
    );
  });

  testWidgets('compact dark cards fit long balances without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = await _storeWith([
      _account(id: 'a1', name: 'Alice'),
      _account(id: 'b1', name: 'Bob'),
    ], 'a1');
    final api = _BalanceFakeApi({
      'token-a1': const AccountBalance(
        walletYuan: 123456.78,
        score: 123456789,
      ),
      'token-b1': const AccountBalance(walletYuan: 0, score: 0),
    });
    final service = AccountService(store: store, apiService: api);
    await service.initialize();
    await _pumpAccountPage(
      tester,
      service: service,
      brightness: Brightness.dark,
      size: const Size(320, 568),
      textScale: 1.3,
    );

    expect(find.byKey(accountBalanceStripKey('a1')), findsOneWidget);
    expect(tester.takeException(), isNull, reason: '小屏大字号溢出');

    final strip = tester.widget<Container>(
      find.byKey(accountBalanceStripKey('a1')),
    );
    final background = (strip.decoration! as BoxDecoration).color!;
    expect(background, HomeT.tintDark);
    final label = tester.widget<Text>(
      find.descendant(
        of: find.byKey(accountBalanceStripKey('a1')),
        matching: find.text('钱包余额'),
      ),
    );
    final value = tester.widget<Text>(
      find.byKey(accountWalletBalanceKey('a1')),
    );
    expect(
      _contrast(label.style!.color!, background),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(value.style!.color!, background),
      greaterThanOrEqualTo(4.5),
    );
  });
}
