import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:drink_water_app/core/models/water_estimate.dart';
import 'package:drink_water_app/core/services/water_estimate_store.dart';
import 'package:drink_water_app/core/theme/app_theme.dart';
import 'package:drink_water_app/features/usage/usage_history_controller.dart';
import 'package:drink_water_app/features/usage/usage_history_page.dart';
import 'package:drink_water_app/features/settings/water_estimate_settings_sheet.dart';

import '../usage/fake_usage_api_service.dart';

class _FakeEstimateStore extends WaterEstimateStore {
  _FakeEstimateStore(this.value);

  WaterEstimate value;

  @override
  Future<WaterEstimate> load() async => value;

  @override
  Future<void> save(WaterEstimate estimate) async {
    value = estimate;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 13, 12);

  tearDown(Get.reset);

  Future<UsageHistoryController> pumpPage(
    WidgetTester tester, {
    WaterEstimate estimate = const WaterEstimate(),
    Size size = const Size(400, 900),
    Brightness brightness = Brightness.light,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = FakeUsageApiService(
      billPages: [
        [
          usageBill(
            id: 'b1',
            at: DateTime(2026, 12, 13, 9),
            payment: 0.16,
          ),
        ],
      ],
      scoreLogs: const [],
    );
    final controller = UsageHistoryController(
      apiService: api,
      accountService: FakeUsageAccountService(),
      estimateStore: _FakeEstimateStore(estimate),
      clock: () => now,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme:
            brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
        home: UsageHistoryPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('settings entry opens prefilled dialog and hides water', (
    tester,
  ) async {
    final controller = await pumpPage(tester);
    expect(find.text('500 ml'), findsWidgets);

    await tester.tap(find.byKey(usageEstimateEntryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(waterEstimateSettingsKey), findsOneWidget);
    final amountField = tester.widget<TextField>(
      find.byKey(waterEstimateAmountFieldKey),
    );
    final volumeField = tester.widget<TextField>(
      find.byKey(waterEstimateVolumeFieldKey),
    );
    expect(amountField.controller?.text, '0.16');
    expect(volumeField.controller?.text, '500');

    await tester.tap(find.byKey(waterEstimateVisibleKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(waterEstimateSaveKey));
    await tester.pumpAndSettle();

    expect(controller.estimate.value.visible, isFalse);
    expect(find.text('500 ml'), findsNothing);
    expect(controller.records.single.totalMilli, 160);
  });

  testWidgets('invalid amount disables save and reset restores defaults', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.byKey(usageEstimateEntryKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(waterEstimateAmountFieldKey), '0');
    await tester.pump();

    final save = tester.widget<FilledButton>(
      find.byKey(waterEstimateSaveKey),
    );
    expect(save.onPressed, isNull);
    expect(find.text('请输入大于 0 的数字'), findsOneWidget);

    await tester.tap(find.byKey(waterEstimateResetKey));
    await tester.pump();
    final amountField = tester.widget<TextField>(
      find.byKey(waterEstimateAmountFieldKey),
    );
    expect(amountField.controller?.text, '0.16');
    final restoredSave = tester.widget<FilledButton>(
      find.byKey(waterEstimateSaveKey),
    );
    expect(restoredSave.onPressed, isNotNull);
  });

  testWidgets('custom ratio applies to summary and record', (tester) async {
    await pumpPage(
      tester,
      estimate: const WaterEstimate(amountYuan: 0.20, volumeMl: 1000),
    );
    expect(find.text('800 ml'), findsWidgets);
  });

  testWidgets('reset restores ratio but keeps visibility off', (tester) async {
    final controller = await pumpPage(
      tester,
      estimate: const WaterEstimate(
        visible: false,
        amountYuan: 0.20,
        volumeMl: 1000,
      ),
    );
    await tester.tap(find.byKey(usageEstimateEntryKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(waterEstimateResetKey));
    await tester.pump();
    await tester.tap(find.byKey(waterEstimateSaveKey));
    await tester.pumpAndSettle();

    expect(controller.estimate.value.visible, isFalse);
    expect(controller.estimate.value.amountYuan, 0.16);
    expect(controller.estimate.value.volumeMl, 500);
  });

  testWidgets('uncomputable ratio disables save', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byKey(usageEstimateEntryKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(waterEstimateAmountFieldKey), '1e-200');
    await tester.enterText(find.byKey(waterEstimateVolumeFieldKey), '1e200');
    await tester.pump();

    final save = tester.widget<FilledButton>(
      find.byKey(waterEstimateSaveKey),
    );
    expect(save.onPressed, isNull);
    expect(find.text('换算比例过大或过小，请调整金额或水量。'), findsOneWidget);
  });

  testWidgets('dark mode compact layout does not overflow', (tester) async {
    await pumpPage(
      tester,
      size: const Size(320, 568),
      brightness: Brightness.dark,
    );
    await tester.tap(find.byKey(usageEstimateEntryKey));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(waterEstimateSettingsKey), findsOneWidget);
  });
}
