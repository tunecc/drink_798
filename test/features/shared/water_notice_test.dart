import 'dart:math' as math;

import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/shared/water_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

// 对比度、色相与彩度的公式与 home_page_ui_test 保持一致：相对亮度按 WCAG
// 实算，不引用任何写死的比值。

double _linear(double channel) {
  final c = channel / 255;
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

double _luminance(Color c) =>
    0.2126 * _linear(c.r * 255) +
    0.7152 * _linear(c.g * 255) +
    0.0722 * _linear(c.b * 255);

double _contrast(Color a, Color b) {
  final hi = math.max(_luminance(a), _luminance(b));
  final lo = math.min(_luminance(a), _luminance(b));
  return (hi + 0.05) / (lo + 0.05);
}

/// 色相（度）。
double _hueOf(Color c) {
  final max = [c.r, c.g, c.b].reduce(math.max);
  final min = [c.r, c.g, c.b].reduce(math.min);
  final d = max - min;
  if (d == 0) return 0.0;
  final h =
      max == c.r
          ? 60 * (((c.g - c.b) / d) % 6)
          : max == c.g
          ? 60 * (((c.b - c.r) / d) + 2)
          : 60 * (((c.r - c.g) / d) + 4);
  return (h + 360) % 360;
}

/// 彩度（0 = 纯灰，1 = 最饱和）。
double _chromaOf(Color c) {
  final max = [c.r, c.g, c.b].reduce(math.max);
  final min = [c.r, c.g, c.b].reduce(math.min);
  return max == 0 ? 0 : (max - min) / max;
}

HomePalette _palette(Brightness brightness) =>
    brightness == Brightness.dark
        ? const HomePalette.dark()
        : const HomePalette.light();

/// 只提供一层 GetMaterialApp：通知画在它的根 Overlay 上，和真实运行时一致。
Future<void> _pumpHost(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  Size size = const Size(400, 900),
  double textScale = 1,
  double topPadding = 0,
  Widget? home,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: topPadding);
  // 通知画在 home 之上的根 Overlay 里，套在 home 外面的 MediaQuery 到不了它，
  // 字号缩放只能从平台层给。
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    GetMaterialApp(
      theme:
          brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
      home: home ?? const Scaffold(body: SizedBox.expand()),
    ),
  );
  await tester.pump();
}

// 动画要到时长之后的那一帧才算结束：恰好推进到时长时值已到位但状态还没
// 变成 completed / dismissed，等它的 Future 不会完成。固定多推 1 毫秒。
final Duration _enter =
    WaterNotice.enterDuration + const Duration(milliseconds: 1);
final Duration _exit =
    WaterNotice.exitDuration + const Duration(milliseconds: 1);

/// 等进场动画播完。
Future<void> _settleIn(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(_enter);
}

/// 关掉当前通知并等它离开树；期间不经过自动收起的 Timer。
Future<void> _drain(WidgetTester tester) async {
  final done = WaterNotice.dismissAll();
  await tester.pump();
  await tester.pump(_exit);
  await tester.pump();
  await done;
}

BoxDecoration _card(WidgetTester tester) =>
    tester.widget<DecoratedBox>(find.byKey(waterNoticeKey)).decoration
        as BoxDecoration;

Color _badgeFill(WidgetTester tester) =>
    (tester.widget<Container>(find.byKey(waterNoticeIconKey)).decoration
            as BoxDecoration)
        .color!;

Icon _glyph(WidgetTester tester) =>
    tester.widget<Icon>(find.byKey(waterNoticeGlyphKey));

Color _messageInk(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(waterNoticeMessageKey)).style!.color!;

void _show(WaterNoticeKind kind, String message) {
  switch (kind) {
    case WaterNoticeKind.success:
      WaterNotice.success(message);
    case WaterNoticeKind.notice:
      WaterNotice.notice(message);
    case WaterNoticeKind.warning:
      WaterNotice.warning(message);
    case WaterNoticeKind.error:
      WaterNotice.error(message);
  }
}

Finder get _notice => find.byKey(waterNoticeKey);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does nothing when there is no overlay to draw on', () {
    expect(() => WaterNotice.success('开始接水'), returnsNormally);
    expect(WaterNotice.debugPendingCount, 0);
  });

  group('position', () {
    testWidgets('sits below the header with 16px side margins', (tester) async {
      await _pumpHost(
        tester,
        home: Scaffold(
          appBar: AppBar(title: const Text('账号')),
          body: const SizedBox.expand(),
        ),
      );
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      final rect = tester.getRect(_notice);
      expect(rect.top, WaterNotice.topOffset);
      expect(rect.left, WaterNotice.sideMargin);
      expect(rect.right, 400 - WaterNotice.sideMargin);
      await _drain(tester);
    });

    testWidgets('stays below the status bar safe area', (tester) async {
      await _pumpHost(tester, topPadding: 44);
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      expect(tester.getRect(_notice).top, 44 + WaterNotice.topOffset);
      await _drain(tester);
    });

    testWidgets('is capped and centred on wide screens', (tester) async {
      await _pumpHost(tester, size: const Size(1000, 900));
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      final rect = tester.getRect(_notice);
      expect(rect.width, WaterNotice.maxWidth);
      expect(rect.center.dx, 500);
      await _drain(tester);
    });
  });

  group('layering', () {
    testWidgets('draws above a dialog and takes the tap there', (tester) async {
      late BuildContext hostContext;
      await _pumpHost(
        tester,
        home: Builder(
          builder: (context) {
            hostContext = context;
            return const SizedBox.expand();
          },
        ),
      );
      showDialog<void>(
        context: hostContext,
        builder: (_) => const AlertDialog(title: Text('故障诊断')),
      );
      await tester.pumpAndSettle();

      WaterNotice.success('诊断信息已复制到剪贴板');
      await _settleIn(tester);
      expect(find.text('故障诊断'), findsOneWidget);
      expect(_notice, findsOneWidget);

      // 通知压在对话框的遮罩之上：这一下点到的是通知，对话框不受影响。
      await tester.tap(_notice);
      await tester.pump();
      await tester.pump(_exit);
      await tester.pump();
      expect(_notice, findsNothing);
      expect(find.text('故障诊断'), findsOneWidget);

      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
    });
  });

  group('surface', () {
    for (final brightness in Brightness.values) {
      final p = _palette(brightness);

      testWidgets('is a water card in ${brightness.name}', (tester) async {
        await _pumpHost(tester, brightness: brightness);
        WaterNotice.success('开始接水');
        await _settleIn(tester);

        final card = _card(tester);
        expect(card.color, p.card);
        expect(card.borderRadius, BorderRadius.circular(WaterNotice.radius));
        final border = card.border! as Border;
        expect(border.top.color, p.hairline);
        expect(border.top.width, 1);
        expect(card.boxShadow, isNotEmpty);

        expect(
          tester.getSize(find.byKey(waterNoticeIconKey)),
          const Size(36, 36),
        );
        final badge =
            tester.widget<Container>(find.byKey(waterNoticeIconKey)).decoration!
                as BoxDecoration;
        expect(badge.shape, BoxShape.circle);
        expect(_messageInk(tester), p.ink);
        await _drain(tester);
      });

      testWidgets(
        'keeps four kinds distinct and legible in ${brightness.name}',
        (tester) async {
          await _pumpHost(tester, brightness: brightness);
          final tones =
              <WaterNoticeKind, ({IconData icon, Color ink, Color fill})>{};
          for (final kind in WaterNoticeKind.values) {
            _show(kind, '提示 ${kind.name}');
            await _settleIn(tester);
            final glyph = _glyph(tester);
            final fill = _badgeFill(tester);
            expect(
              _contrast(glyph.color!, fill),
              greaterThanOrEqualTo(3.0),
              reason: '${brightness.name} 下 ${kind.name} 的图标压在图标底上看不清',
            );
            expect(
              _contrast(_messageInk(tester), p.card),
              greaterThanOrEqualTo(4.5),
              reason: '${brightness.name} 下 ${kind.name} 的正文压在卡面上读不出',
            );
            tones[kind] = (icon: glyph.icon!, ink: glyph.color!, fill: fill);
            await _drain(tester);
          }

          expect(tones.values.map((t) => t.icon).toSet().length, 4);
          expect(tones[WaterNoticeKind.notice]!.ink, p.brandInk);
          final semantic = [
            tones[WaterNoticeKind.success]!,
            tones[WaterNoticeKind.warning]!,
            tones[WaterNoticeKind.error]!,
          ];
          for (final tone in semantic) {
            expect(
              _chromaOf(tone.ink),
              greaterThanOrEqualTo(0.3),
              reason: '${brightness.name} 下语义色几乎没有彩度，色相承载不了类型',
            );
          }
          for (var i = 0; i < semantic.length; i++) {
            for (var j = i + 1; j < semantic.length; j++) {
              final a = _hueOf(semantic[i].ink);
              final b = _hueOf(semantic[j].ink);
              expect((a - b).abs(), greaterThanOrEqualTo(20.0));
            }
          }
        },
      );
    }

    testWidgets('never shows a kind title above the message', (tester) async {
      await _pumpHost(tester);
      WaterNotice.error('添加设备失败');
      await _settleIn(tester);
      for (final title in ['成功', '提示', '错误', '失败', '已复制']) {
        expect(find.text(title), findsNothing);
      }
      expect(find.text('添加设备失败'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('renders its text in the app theme, not the fallback style', (
      tester,
    ) async {
      await _pumpHost(tester);
      WaterNotice.consumption(
        noCharge: false,
        totalYuan: '0.35',
        scoreYuan: '0.10',
        estimatedWater: '1.1 L',
      );
      await _settleIn(tester);

      // MaterialApp 给没有 Material 祖先的 Text 兜底成等宽字体加黄色双下划线。
      // 通知画在根 Overlay 上，正好没有 Material 祖先：必须自己把主题的文字
      // 样式带进来，否则颜色和字号被显式样式盖住、字体和下划线却漏出来，
      // 断言查不出，真机上一眼就能看到。
      final themeStyle =
          Theme.of(
            tester.element(find.byKey(waterNoticeKey)),
          ).textTheme.bodyMedium!;
      for (final key in [waterNoticeMessageKey, waterNoticeAmountKey]) {
        final context = tester.element(find.byKey(key));
        final inherited = DefaultTextStyle.of(context).style;
        expect(
          inherited.fontFamily,
          themeStyle.fontFamily,
          reason: '$key 的文字没有用上主题字体',
        );
        expect(
          inherited.decoration,
          isNot(TextDecoration.underline),
          reason: '$key 的文字带上了兜底样式的下划线',
        );
        expect(
          inherited.fontFamilyFallback,
          themeStyle.fontFamilyFallback,
          reason: '$key 的文字回退字体与主题不一致',
        );
      }
      await _drain(tester);
    });
  });

  group('timing', () {
    testWidgets('slides in within 240ms and stays frame-idle', (tester) async {
      await _pumpHost(tester);
      WaterNotice.success('开始接水');
      await tester.pump();
      double opacity() =>
          tester
              .widget<Opacity>(
                find
                    .ancestor(of: _notice, matching: find.byType(Opacity))
                    .first,
              )
              .opacity;
      final atStart = opacity();
      await tester.pump(const Duration(milliseconds: 120));
      final midway = opacity();
      await tester.pump(const Duration(milliseconds: 120));
      expect(opacity(), 1.0);
      expect(atStart, lessThan(midway));
      expect(midway, lessThan(1.0));

      // 显示期间没有循环动画：pumpAndSettle 必须能结束，通知还在。
      await tester.pumpAndSettle();
      expect(_notice, findsOneWidget);
      await _drain(tester);
    });

    testWidgets('auto-dismisses after the default duration of its kind', (
      tester,
    ) async {
      await _pumpHost(tester);
      final cases = <(VoidCallback show, Duration stays)>[
        (() => WaterNotice.success('开始接水'), const Duration(seconds: 2)),
        (() => WaterNotice.notice('提示'), const Duration(milliseconds: 3500)),
        (
          () => WaterNotice.warning('登录已过期，请重新登录后再试'),
          const Duration(seconds: 5),
        ),
        (() => WaterNotice.error('添加设备失败'), const Duration(seconds: 5)),
        (
          () => WaterNotice.consumption(noCharge: false, totalYuan: '0.35'),
          const Duration(seconds: 5),
        ),
      ];
      for (final c in cases) {
        c.$1();
        await tester.pump();
        await tester.pump(c.$2 - const Duration(milliseconds: 1));
        expect(_notice, findsOneWidget, reason: '未到时长就提前收起');
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(_exit);
        await tester.pump();
        expect(_notice, findsNothing, reason: '到了时长没有自动收起');
      }
    });

    testWidgets('honours an explicit duration', (tester) async {
      await _pumpHost(tester);
      WaterNotice.error('登录异常', duration: const Duration(seconds: 8));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 7900));
      expect(_notice, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(_exit);
      await tester.pump();
      expect(_notice, findsNothing);
    });
  });

  group('dismiss gestures', () {
    testWidgets('a tap closes the notice', (tester) async {
      await _pumpHost(tester);
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      await tester.tap(_notice);
      await tester.pump();
      await tester.pump(_exit);
      await tester.pump();
      expect(_notice, findsNothing);
    });

    testWidgets('a swipe up closes the notice, a small nudge does not', (
      tester,
    ) async {
      await _pumpHost(tester);
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      await tester.drag(_notice, const Offset(0, -10));
      await tester.pump();
      expect(_notice, findsOneWidget);

      await tester.drag(_notice, const Offset(0, -80));
      await tester.pump();
      await tester.pump(_exit);
      await tester.pump();
      expect(_notice, findsNothing);
    });
  });

  group('queue', () {
    testWidgets('shows one at a time in trigger order and skips repeats', (
      tester,
    ) async {
      await _pumpHost(tester);
      WaterNotice.success('第一条');
      WaterNotice.notice('第二条');
      // 与正在显示的那条完全相同：不重复排队。
      WaterNotice.success('第一条');
      WaterNotice.warning('第三条');
      await tester.pump();
      expect(find.text('第一条'), findsOneWidget);
      expect(WaterNotice.debugPendingCount, 2);

      Future<void> pass(Duration shown) async {
        await tester.pump(shown);
        await tester.pump(_exit);
        await tester.pump();
      }

      await pass(const Duration(seconds: 2));
      expect(find.text('第一条'), findsNothing);
      expect(find.text('第二条'), findsOneWidget);
      expect(_notice, findsOneWidget);

      await pass(const Duration(milliseconds: 3500));
      expect(find.text('第二条'), findsNothing);
      expect(find.text('第三条'), findsOneWidget);
      expect(WaterNotice.debugPendingCount, 0);

      await _drain(tester);
    });
  });

  group('consumption', () {
    testWidgets('lays the record out like a bill', (tester) async {
      await _pumpHost(tester);
      WaterNotice.consumption(
        noCharge: false,
        totalYuan: '0.35',
        scoreYuan: '0.10',
        walletYuan: '0.25',
        estimatedWater: '1.1 L',
      );
      await _settleIn(tester);

      expect(find.text('本次消费'), findsOneWidget);
      final amount = tester.widget<Text>(find.byKey(waterNoticeAmountKey));
      expect(amount.data, '¥0.35');
      expect(amount.style!.fontSize, 20);
      expect(amount.style!.fontWeight, FontWeight.w700);
      expect(amount.style!.color, _palette(Brightness.light).brandInk);
      // 各行都是单个普通 Text：按文字查找才能定位到。
      expect(find.text('积分抵扣 ¥0.10 · 钱包支付 ¥0.25'), findsOneWidget);
      expect(find.text('水量约 1.1 L'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('omits water when the estimate is hidden', (tester) async {
      await _pumpHost(tester);
      WaterNotice.consumption(noCharge: false, totalYuan: '0.35');
      await _settleIn(tester);
      expect(find.textContaining('水量约'), findsNothing);
      expect(find.textContaining('积分抵扣'), findsNothing);
      await _drain(tester);
    });

    testWidgets('reports a zero-cost session without an amount', (
      tester,
    ) async {
      await _pumpHost(tester);
      WaterNotice.consumption(noCharge: true);
      await _settleIn(tester);
      expect(find.text('本次未产生费用'), findsOneWidget);
      expect(find.byKey(waterNoticeAmountKey), findsNothing);
      expect(find.textContaining('水量约'), findsNothing);
      await _drain(tester);
    });
  });

  group('compact and long text', () {
    for (final brightness in Brightness.values) {
      testWidgets('wraps and scrolls inside the card (${brightness.name})', (
        tester,
      ) async {
        await _pumpHost(
          tester,
          brightness: brightness,
          size: const Size(320, 568),
          textScale: 1.3,
        );
        WaterNotice.notice(
          List.generate(40, (i) => '第 ${i + 1} 行 Token 无效或已过期').join('\n'),
        );
        await _settleIn(tester);

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(_notice).height,
          lessThanOrEqualTo(568 * WaterNotice.maxBodyFraction + 0.01),
        );
        final position =
            tester
                .state<ScrollableState>(
                  find.descendant(
                    of: _notice,
                    matching: find.byType(Scrollable),
                  ),
                )
                .position;
        expect(position.maxScrollExtent, greaterThan(0));

        // 从正文中间起手的上滑归正文：滚动而不是关闭。
        await tester.drag(_notice, const Offset(0, -120));
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));
        expect(_notice, findsOneWidget);

        // 滚到底之后继续上滑才关闭。
        for (
          var i = 0;
          i < 40 && position.pixels < position.maxScrollExtent;
          i++
        ) {
          await tester.drag(_notice, const Offset(0, -150));
          await tester.pumpAndSettle();
        }
        expect(position.pixels, closeTo(position.maxScrollExtent, 1));
        expect(_notice, findsOneWidget);

        await tester.drag(_notice, const Offset(0, -80));
        await tester.pump();
        await tester.pump(_exit);
        await tester.pump();
        expect(_notice, findsNothing);
      });
    }
  });

  group('semantics', () {
    testWidgets('is a live region that reads out its message', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpHost(tester);
      WaterNotice.success('开始接水');
      await _settleIn(tester);

      final node = tester.getSemantics(_notice);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, '开始接水');
      await _drain(tester);
      handle.dispose();
    });

    testWidgets('reads out every line of a consumption record', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpHost(tester);
      WaterNotice.consumption(
        noCharge: false,
        totalYuan: '0.35',
        scoreYuan: '0.10',
        walletYuan: '0.25',
        estimatedWater: '1.1 L',
      );
      await _settleIn(tester);

      final label = tester.getSemantics(_notice).label;
      expect(label, '本次消费 ¥0.35，积分抵扣 ¥0.10，钱包支付 ¥0.25，水量约 1.1 L');
      await _drain(tester);
      handle.dispose();
    });
  });
}
