import 'dart:math' as math;

import 'package:drink_water_app/features/home/home_palette.dart';
import 'package:drink_water_app/features/shared/water_skeleton.dart';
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

Widget _host(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('WaterSkeletonColors', () {
    test('skeletons stay distinguishable from page and card in both modes', () {
      for (final palette in [HomePalette.light(), HomePalette.dark()]) {
        final base = WaterSkeletonColors.base(palette);
        final highlight = WaterSkeletonColors.highlight(palette);
        expect(highlight, isNot(base));
        expect(
          _contrast(base, palette.page),
          greaterThanOrEqualTo(1.15),
          reason: 'skeleton base must read against the page',
        );
        expect(
          _contrast(base, palette.card),
          greaterThanOrEqualTo(1.15),
          reason: 'skeleton base must read against the card',
        );
      }
    });
  });

  group('WaterSkeleton', () {
    testWidgets('sweeps a shimmer once and then settles', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WaterSkeleton(
              child: WaterSkeletonBox(width: 120, height: 20),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final containerFinder = find.descendant(
        of: find.byType(WaterSkeleton),
        matching: find.byType(Container),
      );
      final painted = tester.widget<Container>(containerFinder.first);
      final decoration = painted.decoration! as BoxDecoration;
      expect(decoration.gradient, isNotNull);
      final firstStops = List<double>.from(decoration.gradient!.stops!);

      await tester.pump(const Duration(milliseconds: 300));
      final moved = tester.widget<Container>(containerFinder.first);
      final movedStops = (moved.decoration! as BoxDecoration).gradient!.stops!;
      expect(movedStops, isNot(firstStops));

      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion shows a static block with no gradient', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const WaterSkeleton(
            child: WaterSkeletonBox(width: 120, height: 20),
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();

      final containerFinder = find
          .descendant(
            of: find.byType(WaterSkeleton),
            matching: find.byType(Container),
          )
          .first;
      final painted = tester.widget<Container>(containerFinder);
      final decoration = painted.decoration! as BoxDecoration;
      expect(decoration.color, isNotNull);
      expect(decoration.gradient, isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('WaterListSkeleton exposes loading semantics and scrolls', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WaterListSkeleton(key: Key('s'), itemCount: 3),
          ),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('加载中'), findsOneWidget);
      expect(find.byType(WaterSkeletonBox), findsNWidgets(4));
      await tester.pumpAndSettle();
    });
  });
}
