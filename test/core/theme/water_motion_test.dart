import 'package:drink_water_app/core/theme/water_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WaterMotion tokens', () {
    test('durations follow a fast < normal < slow < ambient rhythm', () {
      expect(WaterMotion.fast < WaterMotion.normal, isTrue);
      expect(WaterMotion.normal < WaterMotion.slow, isTrue);
      expect(WaterMotion.normal < WaterMotion.page, isTrue);
      expect(WaterMotion.dialog < WaterMotion.page, isTrue);
      expect(WaterMotion.staggerItem < WaterMotion.number, isTrue);
      expect(WaterMotion.slow < WaterMotion.ambient, isTrue);
      expect(WaterMotion.page, const Duration(milliseconds: 320));
      expect(WaterMotion.sheet, const Duration(milliseconds: 320));
      expect(WaterMotion.staggerItem, const Duration(milliseconds: 220));
    });

    test('stagger delay grows with index and caps at max index', () {
      expect(WaterMotion.staggerTotal(0), WaterMotion.staggerItem);
      expect(
        WaterMotion.staggerDelay(2),
        WaterMotion.staggerStep * 2,
      );
      expect(
        WaterMotion.staggerDelay(WaterMotion.staggerMaxIndex),
        WaterMotion.staggerStep * WaterMotion.staggerMaxIndex,
      );
      expect(
        WaterMotion.staggerDelay(WaterMotion.staggerMaxIndex + 3),
        WaterMotion.staggerStep * WaterMotion.staggerMaxIndex,
      );
      expect(WaterMotion.staggerDelay(-1), Duration.zero);
      expect(
        WaterMotion.staggerTotal(1),
        WaterMotion.staggerStep + WaterMotion.staggerItem,
      );
    });

    test('spacing scale is strictly ascending', () {
      const scale = [
        WaterSpace.xs,
        WaterSpace.sm,
        WaterSpace.md,
        WaterSpace.lg,
        WaterSpace.xl,
        WaterSpace.xxl,
      ];
      for (var i = 1; i < scale.length; i++) {
        expect(scale[i], greaterThan(scale[i - 1]));
      }
      expect(WaterSpace.xs, 4);
    });
  });
}
