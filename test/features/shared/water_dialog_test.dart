import 'dart:math' as math;

import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/core/theme/water_motion.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/shared/water_dialog.dart';
import 'package:drink_water_app/features/shared/water_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _lin(int channel) {
  final v = channel / 255.0;
  return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
}

double _luminance(Color color) {
  final c = color.withValues(alpha: 1);
  return 0.2126 * _lin((c.r * 255).round()) +
      0.7152 * _lin((c.g * 255).round()) +
      0.0722 * _lin((c.b * 255).round());
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _dialogHost({
  required void Function(BuildContext context) onOpen,
  bool reduceMotion = false,
  ThemeData? theme,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
    // 放在 builder 里，让 Navigator 上方的弹层/对话框路由也继承减少动画开关。
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => onOpen(context),
            child: const Text('打开'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('showWaterDialog / WaterDialog', () {
    testWidgets('fades and scales in on a palette card surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        _dialogHost(
          onOpen: (context) => showWaterDialog<void>(
            context: context,
            builder: (dialogContext) {
              final p = HomePalette.of(dialogContext);
              return WaterDialog(
                title: '确认操作',
                content: Text('水主题内容', style: waterDialogBodyStyle(p)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: waterDialogPrimaryTextStyle(p),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    style: waterDialogFilledStyle(p),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('确定'),
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byType(FadeTransition), findsWidgets);
      expect(find.byType(ScaleTransition), findsWidgets);

      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('确认操作'), findsOneWidget);

      final palette = HomePalette.of(tester.element(find.byType(Dialog)));
      final surface = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            ),
          )
          .first;
      expect(surface.color, palette.card);
      expect(
        _contrast(palette.ink, palette.card),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(palette.brandInk, palette.card),
        greaterThanOrEqualTo(4.5),
      );

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('supports dark theme with a legible surface', (tester) async {
      await tester.pumpWidget(
        _dialogHost(
          theme: AppTheme.darkTheme,
          onOpen: (context) => showWaterDialog<void>(
            context: context,
            builder: (dialogContext) {
              final p = HomePalette.of(dialogContext);
              return WaterDialog(
                title: '深色',
                content: Text('说明', style: waterDialogBodyStyle(p)),
                actions: [
                  FilledButton(
                    style: waterDialogFilledStyle(p),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      final palette = HomePalette.of(tester.element(find.byType(Dialog)));
      expect(palette.isDark, isTrue);
      final style = waterDialogFilledStyle(palette);
      final bg = style.backgroundColor!.resolve({})!;
      final fg = style.foregroundColor!.resolve({})!;
      expect(_contrast(bg, fg), greaterThanOrEqualTo(4.5));
    });

    testWidgets('reduced motion skips the transition duration', (
      tester,
    ) async {
      await tester.pumpWidget(
        _dialogHost(
          reduceMotion: true,
          onOpen: (context) => showWaterDialog<void>(
            context: context,
            builder: (_) => const WaterDialog(title: '无动画', content: Text('内容')),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(Dialog),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
    });

    testWidgets('barrier tap dismisses when allowed', (tester) async {
      await tester.pumpWidget(
        _dialogHost(
          onOpen: (context) => showWaterDialog<void>(
            context: context,
            builder: (_) => const WaterDialog(title: '可关闭'),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });
  });

  group('showWaterSheet / WaterSheetRow', () {
    testWidgets('unifies surface, grabber, title and water rows', (
      tester,
    ) async {
      const sheetKey = Key('sheet-surface');
      const grabberKey = Key('sheet-grabber');
      const rowKey = Key('sheet-row');
      var tapped = false;

      await tester.pumpWidget(
        _dialogHost(
          onOpen: (context) => showWaterSheet<void>(
            context: context,
            title: '统一弹层',
            surfaceKey: sheetKey,
            grabberKey: grabberKey,
            child: WaterSheetRow(
              key: rowKey,
              leading: const Icon(Icons.circle),
              title: '第一行',
              subtitle: '说明文字',
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isTrue);

      await tester.pumpAndSettle();
      expect(find.byKey(sheetKey), findsOneWidget);
      expect(find.text('统一弹层'), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
      expect(find.byType(WaterSheetRow), findsOneWidget);

      final palette = HomePalette.light();
      final sheet = tester.widget<Material>(find.byKey(sheetKey));
      expect(sheet.color, palette.card);
      expect(
        _contrast(palette.card, palette.page),
        greaterThanOrEqualTo(1.15),
      );
      final grabber = tester.widget<Container>(find.byKey(grabberKey));
      final grabberColor = (grabber.decoration! as BoxDecoration).color!;
      expect(grabberColor, palette.tint);
      expect(
        _contrast(grabberColor, palette.card),
        greaterThanOrEqualTo(1.15),
      );

      await tester.tap(find.byKey(rowKey));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('reduced motion opens without a sheet transition', (
      tester,
    ) async {
      await tester.pumpWidget(
        _dialogHost(
          reduceMotion: true,
          onOpen: (context) => showWaterSheet<void>(
            context: context,
            title: '无动画弹层',
            child: const SizedBox(height: 40),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      expect(find.text('无动画弹层'), findsOneWidget);
      expect(
        WaterMotion.reduceMotionOf(tester.element(find.text('无动画弹层'))),
        isTrue,
      );
      await tester.pumpAndSettle();
    });
  });
}
