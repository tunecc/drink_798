import 'package:shared_preferences/shared_preferences.dart';

import '../models/water_estimate.dart';

/// 预估水量设置的本地持久化；全局生效，不按账号隔离。
class WaterEstimateStore {
  static const String visibleKey = 'water_estimate_visible';
  static const String amountKey = 'water_estimate_amount_yuan';
  static const String volumeKey = 'water_estimate_volume_ml';

  Future<WaterEstimate> load() async {
    final prefs = await SharedPreferences.getInstance();
    return decode(prefs);
  }

  Future<void> save(WaterEstimate estimate) async {
    final prefs = await SharedPreferences.getInstance();
    final safe = estimate.ratioValid
        ? estimate
        : estimate.copyWith(
            amountYuan: WaterEstimate.defaultAmountYuan,
            volumeMl: WaterEstimate.defaultVolumeMl,
          );
    await prefs.setBool(visibleKey, safe.visible);
    await prefs.setDouble(amountKey, safe.amountYuan);
    await prefs.setDouble(volumeKey, safe.volumeMl);
  }

  /// 从已取得的偏好实例解码；缺省、损坏或比例不可计算时回落到默认比例。
  static WaterEstimate decode(SharedPreferences prefs) {
    final visible = prefs.get(visibleKey);
    final amount = _positiveDouble(prefs.get(amountKey));
    final volume = _positiveDouble(prefs.get(volumeKey));
    final estimate = WaterEstimate(
      visible: visible is bool ? visible : true,
      amountYuan: amount ?? WaterEstimate.defaultAmountYuan,
      volumeMl: volume ?? WaterEstimate.defaultVolumeMl,
    );
    if (estimate.ratioValid) return estimate;
    return estimate.copyWith(
      amountYuan: WaterEstimate.defaultAmountYuan,
      volumeMl: WaterEstimate.defaultVolumeMl,
    );
  }

  static double? _positiveDouble(Object? value) {
    final parsed = value is num ? value.toDouble() : double.tryParse('$value');
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return parsed;
  }
}
