import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/water_estimate.dart';
import 'package:drink_water_app/core/services/water_estimate_store.dart';
import 'package:drink_water_app/features/home/home_controller.dart';

import '../usage/fake_usage_api_service.dart';
import 'fake_home_api_service.dart';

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

  test('home summary uses the persisted estimate ratio', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 13, 12);
    final api = FakeHomeApiService(
      usageBillPages: [
        [
          usageBill(
            id: 'b1',
            at: DateTime(2026, 12, 13, 9),
            payment: 0.16,
          ),
        ],
      ],
    );
    final controller = HomeController(
      apiService: api,
      accountService: FakeUsageAccountService(),
      estimateStore: _FakeEstimateStore(
        const WaterEstimate(visible: false, amountYuan: 0.20, volumeMl: 1000),
      ),
      clock: () => now,
    );

    await controller.refreshUsageSummary();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.usageSummaryVisible.value, isTrue);
    expect(controller.waterEstimate.value.visible, isFalse);
    expect(controller.waterEstimate.value.volumeMl, 1000);
    expect(controller.usageSummary.value?.today.totalMilli, 160);
    expect(controller.usageSummary.value?.today.waterMillilitres, 800);
  });
}
