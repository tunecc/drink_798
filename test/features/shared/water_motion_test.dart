import 'package:drink_water_app/core/theme/water_motion.dart';
import 'package:drink_water_app/features/shared/water_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget host(Widget child, {bool reduceMotion = false}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('WaterHaptics', () {
    test('maps each semantic action to a system haptic', () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      WaterHaptics.selection();
      WaterHaptics.light();
      WaterHaptics.medium();
      WaterHaptics.success();
      WaterHaptics.warning();
      await Future<void>.delayed(Duration.zero);

      expect(
        calls.map((call) => call.method).toSet(),
        {'HapticFeedback.vibrate'},
      );
      expect(
        calls.map((call) => call.arguments).toList(),
        [
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.heavyImpact',
        ],
      );
    });
  });

  group('WaterPressable', () {
    const childKey = Key('pressable-child');

    testWidgets('scales down while pressed and springs back', (tester) async {
      await tester.pumpWidget(
        host(
          const WaterPressable(
            child: SizedBox(
              key: childKey,
              width: 120,
              height: 48,
              child: ColoredBox(color: Colors.blue),
            ),
          ),
        ),
      );

      final scaleFinder = find.descendant(
        of: find.byType(WaterPressable),
        matching: find.byType(AnimatedScale),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump(WaterMotion.fast);
      expect(tester.widget<AnimatedScale>(scaleFinder).scale, lessThan(1));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(scaleFinder).scale, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stays at full scale when motion is reduced', (tester) async {
      await tester.pumpWidget(
        host(
          const WaterPressable(
            child: SizedBox(
              key: childKey,
              width: 120,
              height: 48,
              child: ColoredBox(color: Colors.blue),
            ),
          ),
          reduceMotion: true,
        ),
      );

      final scaleFinder = find.descendant(
        of: find.byType(WaterPressable),
        matching: find.byType(AnimatedScale),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump();
      final pressed = tester.widget<AnimatedScale>(scaleFinder);
      expect(pressed.scale, 1);
      expect(pressed.duration, Duration.zero);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('WaterStaggeredEntrance', () {
    testWidgets('fades and slides in, then settles fully visible', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const WaterStaggeredEntrance(index: 1, child: Text('条目')),
        ),
      );
      await tester.pump();

      final fadeFinder = find.descendant(
        of: find.byType(WaterStaggeredEntrance),
        matching: find.byType(FadeTransition),
      );
      expect(fadeFinder, findsOneWidget);
      expect(tester.widget<FadeTransition>(fadeFinder).opacity.value, lessThan(1));

      await tester.pumpAndSettle();
      expect(tester.widget<FadeTransition>(fadeFinder).opacity.value, 1);
      expect(find.text('条目'), findsOneWidget);
    });

    testWidgets('renders directly without motion when reduced', (tester) async {
      await tester.pumpWidget(
        host(
          const WaterStaggeredEntrance(index: 2, child: Text('条目')),
          reduceMotion: true,
        ),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(WaterStaggeredEntrance),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      expect(find.text('条目'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('waterRoute / waterPush', () {
    testWidgets('pushes with a fade + slide transition from tokens', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => waterPush<void>(
                    context,
                    const Scaffold(body: Center(child: Text('下一页'))),
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(FadeTransition), findsWidgets);
      expect(find.byType(SlideTransition), findsWidgets);

      await tester.pumpAndSettle();
      expect(find.text('下一页'), findsOneWidget);
    });

    testWidgets('route durations collapse to zero under reduce motion', (
      tester,
    ) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                captured = context;
                return const Scaffold(body: Text('首页'));
              },
            ),
          ),
        ),
      );

      final route = waterRoute<void>(
        captured,
        const Scaffold(body: Text('目标页')),
      );
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
    });

    testWidgets('normal route duration equals the page token', (
      tester,
    ) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              captured = context;
              return const Scaffold(body: Text('首页'));
            },
          ),
        ),
      );

      final route = waterRoute<void>(
        captured,
        const Scaffold(body: Text('目标页')),
      );
      expect(route.transitionDuration, WaterMotion.page);
      expect(route.reverseTransitionDuration, WaterMotion.page);
    });
  });
}
