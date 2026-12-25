import 'dart:math' as math;

import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/core/widgets/app_form_fields.dart';
import 'package:drink_water_app/features/home/home_palette.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final name in ['light', 'dark']) {
    testWidgets('form controls follow the water palette in $name', (
      tester,
    ) async {
      final theme = name == 'light'
          ? AppTheme.lightTheme
          : AppTheme.darkTheme;
      final controller = TextEditingController();
      var pressed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                AppTextField(
                  controller: controller,
                  label: '手机号',
                  hintText: '请输入手机号',
                  prefixIcon: Icons.phone,
                ),
                AppPrimaryButton(
                  onPressed: () => pressed = true,
                  child: const Text('登录'),
                ),
              ],
            ),
          ),
        ),
      );

      final palette = HomePalette.of(
        tester.element(find.byType(AppTextField)),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      final decoration = field.decoration!;
      expect(decoration.fillColor, palette.page);
      expect(field.style?.color, palette.ink);
      expect(decoration.hintStyle?.color, palette.inkSecondary);
      final enabled = decoration.enabledBorder! as OutlineInputBorder;
      expect(enabled.borderSide.color, palette.hairline);
      final focused = decoration.focusedBorder! as OutlineInputBorder;
      expect(focused.borderSide.color, palette.brandInk);

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final background = button.style!.backgroundColor!.resolve({})!;
      final foreground = button.style!.foregroundColor!.resolve({})!;
      expect(
        background,
        palette.isDark ? palette.brandInk : HomeT.accentStart,
      );
      expect(foreground, palette.isDark ? palette.page : Colors.white);
      expect(_contrast(background, foreground), greaterThanOrEqualTo(4.5));

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(pressed, isTrue);
      controller.dispose();
    });
  }

  testWidgets('loading button keeps indicator and disables tap', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: AppPrimaryButton(
            loading: true,
            onPressed: () => pressed = true,
            child: const Text('登录'),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('登录'), findsNothing);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(pressed, isFalse);
  });
}
