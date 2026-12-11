/// 积分与现金的固定换算：1000 积分 = ¥1.00。
///
/// 与参考实现 life-798 / ilife798 一致。服务端未下发兑换比例，这里只用于
/// 展示积分等值，不参与真实结算。
const int scorePerYuan = 1000;

/// 把积分点数格式化成余额条使用的现金等值，例如 `≈¥2.38`。
String formatScoreMoney(int score) {
  final yuan = score / scorePerYuan;
  return '≈¥${yuan.toStringAsFixed(2)}';
}
