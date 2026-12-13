import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/water_estimate.dart';
import 'package:drink_water_app/core/models/water_usage.dart';
import 'package:drink_water_app/core/services/water_estimate_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WaterEstimate conversion', () {
    test('default ratio converts ¥0.16 to 500 ml', () {
      const estimate = WaterEstimate();
      expect(estimate.waterMillilitresForMilli(160), 500);
      expect(formatEstimatedWater(500), '500 ml');
    });

    test('custom ratio ¥0.20 ↔ 1000 ml converts ¥0.16 to 800 ml', () {
      const estimate = WaterEstimate(amountYuan: 0.20, volumeMl: 1000);
      expect(estimate.waterMillilitresForMilli(160), 800);
    });

    test('litre formatting keeps one decimal', () {
      expect(formatEstimatedWater(1000), '1.0 L');
      expect(formatEstimatedWater(3125), '3.1 L');
      expect(formatEstimatedWater(999), '1.0 L');
    });

    test('zero or negative cost produces 0 ml, never negative', () {
      const estimate = WaterEstimate();
      expect(estimate.waterMillilitresForMilli(0), 0);
      expect(estimate.waterMillilitresForMilli(-100), 0);
      expect(formatEstimatedWater(-50), '0 ml');
    });

    test('invalid ratio is rejected without dividing by zero', () {
      const estimate = WaterEstimate(amountYuan: 0, volumeMl: 500);
      expect(estimate.ratioValid, isFalse);
      expect(estimate.waterMillilitresForMilli(160), 0);
    });

    test('extreme but finite ratio that overflows is rejected', () {
      const estimate = WaterEstimate(amountYuan: 1e-200, volumeMl: 1e200);
      expect(estimate.ratioValid, isFalse);
      expect(estimate.waterMillilitresForMilli(160), 0);
    });

    test('water usage default helpers keep old behavior', () {
      expect(waterMillilitresForMilli(320), 1000);
      expect(formatUsageWater(1000), '1.0 L');
    });
  });

  group('WaterEstimateStore', () {
    test('uses defaults when nothing is stored', () async {
      SharedPreferences.setMockInitialValues({});
      final estimate = await WaterEstimateStore().load();
      expect(estimate.visible, isTrue);
      expect(estimate.amountYuan, 0.16);
      expect(estimate.volumeMl, 500);
    });

    test('persists and reloads custom settings', () async {
      SharedPreferences.setMockInitialValues({});
      final store = WaterEstimateStore();
      await store.save(
        const WaterEstimate(visible: false, amountYuan: 0.20, volumeMl: 1000),
      );
      final reloaded = await store.load();
      expect(reloaded.visible, isFalse);
      expect(reloaded.amountYuan, 0.20);
      expect(reloaded.volumeMl, 1000);
    });

    test('corrupted fields fall back to defaults', () async {
      SharedPreferences.setMockInitialValues({
        WaterEstimateStore.visibleKey: 'not-a-bool',
        WaterEstimateStore.amountKey: -1.0,
        WaterEstimateStore.volumeKey: 'abc',
      });
      final estimate = await WaterEstimateStore().load();
      expect(estimate.visible, isTrue);
      expect(estimate.amountYuan, 0.16);
      expect(estimate.volumeMl, 500);
    });

    test('uncomputable ratio falls back but keeps visibility', () async {
      SharedPreferences.setMockInitialValues({
        WaterEstimateStore.visibleKey: false,
        WaterEstimateStore.amountKey: 1e-200,
        WaterEstimateStore.volumeKey: 1e200,
      });
      final estimate = await WaterEstimateStore().load();
      expect(estimate.visible, isFalse);
      expect(estimate.amountYuan, 0.16);
      expect(estimate.volumeMl, 500);
    });
  });
}
