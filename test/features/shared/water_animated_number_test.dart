import 'package:drink_water_app/core/theme/water_motion.dart';
import 'package:drink_water_app/features/shared/water_animated_number.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('first build shows the exact value immediately', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WaterAnimatedNumber(
            value: 12.34,
            formatter: _money,
            textKey: Key('amount'),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.byKey(const Key('amount'))).data,
      '¥12.34',
    );
  });

  testWidgets('animates from the old value to the new value on change', (
    tester,
  ) async {
    final value = ValueNotifier<double>(10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<double>(
            valueListenable: value,
            builder: (context, current, _) => WaterAnimatedNumber(
              value: current,
              formatter: _money,
              textKey: const Key('amount'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('¥10.00'), findsOneWidget);

    value.value = 20;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.widget<Text>(find.byKey(const Key('amount'))).data!;
    expect(mid, isNot('¥10.00'));
    expect(mid, isNot('¥20.00'));

    await tester.pumpAndSettle();
    expect(find.text('¥20.00'), findsOneWidget);
  });

  testWidgets('reduced motion jumps straight to the new value', (
    tester,
  ) async {
    final value = ValueNotifier<double>(10);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: ValueListenableBuilder<double>(
              valueListenable: value,
              builder: (context, current, _) => WaterAnimatedNumber(
                value: current,
                formatter: _money,
              ),
            ),
          ),
        ),
      ),
    );

    value.value = 25;
    await tester.pump();
    expect(find.text('¥25.00'), findsOneWidget);

    final tween = tester.widget<TweenAnimationBuilder<double>>(
      find.byType(TweenAnimationBuilder<double>),
    );
    expect(tween.duration, Duration.zero);
    expect(WaterMotion.number, isNotNull);
  });
}

String _money(double value) => '¥${value.toStringAsFixed(2)}';
