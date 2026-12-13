/// 预估水量设置：显示开关与统一换算比例。
///
/// 只用于展示，不参与真实计费；比例为「金额（元）↔ 水量（ml）」。
class WaterEstimate {
  const WaterEstimate({
    this.visible = true,
    this.amountYuan = defaultAmountYuan,
    this.volumeMl = defaultVolumeMl,
  });

  static const double defaultAmountYuan = 0.16;
  static const double defaultVolumeMl = 500;

  final bool visible;
  final double amountYuan;
  final double volumeMl;

  /// 金额与水量都为有限正数，且换算比例本身可计算时才可参与换算。
  bool get ratioValid {
    if (!amountYuan.isFinite ||
        amountYuan <= 0 ||
        !volumeMl.isFinite ||
        volumeMl <= 0) {
      return false;
    }
    final ratio = volumeMl / amountYuan;
    return ratio.isFinite && ratio > 0;
  }

  WaterEstimate copyWith({bool? visible, double? amountYuan, double? volumeMl}) {
    return WaterEstimate(
      visible: visible ?? this.visible,
      amountYuan: amountYuan ?? this.amountYuan,
      volumeMl: volumeMl ?? this.volumeMl,
    );
  }

  /// 按毫元计算估算毫升：毫元 / 1000 × 水量 ÷ 金额。
  ///
  /// 非法比例或非正花费返回 0，不显示负数水量。
  int waterMillilitresForMilli(int totalMilli) {
    if (totalMilli <= 0 || !ratioValid) return 0;
    final millilitres = totalMilli / 1000.0 * volumeMl / amountYuan;
    if (!millilitres.isFinite || millilitres <= 0) return 0;
    return millilitres.floor();
  }

  /// 直接按积分（1 积分 = 1 毫元）计算并格式化。
  String waterTextForPoints(int points) => formatEstimatedWater(
    waterMillilitresForMilli(points),
  );

  /// 金额文本，去掉多余的小数 0（例如 `0.16`、`500`）。
  String get amountText => _trimNumber(amountYuan);

  String get volumeText => _trimNumber(volumeMl);

  static String _trimNumber(double value) {
    if (!value.isFinite) return '';
    final fixed = value.toStringAsFixed(4);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}

/// 估算水量格式：不足 1 L 四舍五入到 10 ml，达到 1 L 用 L 保留一位小数。
String formatEstimatedWater(int millilitres) {
  final safe = millilitres < 0 ? 0 : millilitres;
  final rounded = ((safe + 5) ~/ 10) * 10;
  if (rounded >= 1000) {
    return '${(safe / 1000).toStringAsFixed(1)} L';
  }
  return '$rounded ml';
}
