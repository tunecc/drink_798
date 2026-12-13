import 'water_estimate.dart';
import 'water_usage.dart';

/// 积分概览。
class ScoreOverview {
  const ScoreOverview({required this.validScore, required this.totalScore});

  final int validScore;
  final int totalScore;
}

/// 一条积分流水。
class ScoreLogEntry {
  const ScoreLogEntry({
    required this.occurredAt,
    required this.points,
    required this.title,
    required this.isIncome,
  });

  final DateTime? occurredAt;

  /// 带符号的积分变动：收入为正，支出为负。
  final int points;

  final String title;
  final bool isIncome;

  String get pointsText => points > 0 ? '+$points' : '$points';

  String get timeText =>
      occurredAt == null ? '--' : formatShortDateTime(occurredAt!);
}

/// 支付构成中的一项。
class PaymentPart {
  const PaymentPart({required this.label, required this.value});

  final String label;
  final String value;
}

/// 账单明细中的支付构成。
class PaymentBreakdown {
  const PaymentBreakdown({required this.totalMilli, required this.parts});

  final int totalMilli;
  final List<PaymentPart> parts;

  String get totalText => formatUsageYuan(totalMilli);
}

/// 解析积分概览响应 `data.accScoreRsp`；失败或缺失时返回 null。
ScoreOverview? parseScoreOverview(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  if (data is! Map) return null;
  final acc = data['accScoreRsp'];
  if (acc is! Map) return null;
  final valid = _intOf(acc['validScore']);
  if (valid == null || valid < 0) return null;
  final total = _intOf(acc['totalScore']);
  return ScoreOverview(
    validScore: valid,
    totalScore: total == null || total < 0 ? valid : total,
  );
}

/// 解析积分流水；接口失败或形状异常返回 null，空数组表示没有记录。
///
/// 方向判定对照 life-798：`type=107` 或存在 `data.spend` 为支出；
/// `type=101`/`src=101` 为收入；否则看方向文本，最后按数值符号。
List<ScoreLogEntry>? parseScoreLogs(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  final raw = data is List
      ? data
      : data is Map
      ? (data['records'] ?? data['items'] ?? data['list'])
      : null;
  if (raw is! List) return null;

  final logs = <ScoreLogEntry>[];
  for (final entry in raw) {
    if (entry is! Map) continue;
    final item = _stringKeyMap(entry);
    final dataMap = item['data'] is Map
        ? _stringKeyMap(item['data'] as Map)
        : const <String, dynamic>{};
    final score = _readScore(item, dataMap);
    if (score == null) continue;
    final isIncome = _readIncome(item, dataMap, score);
    final points = score == 0
        ? 0
        : isIncome
        ? score.abs()
        : -score.abs();
    logs.add(
      ScoreLogEntry(
        occurredAt: _timeOf(item),
        points: points,
        title: _readTitle(item, dataMap, points),
        isIncome: isIncome,
      ),
    );
  }
  logs.sort((a, b) {
    final at = a.occurredAt;
    final bt = b.occurredAt;
    if (at == null && bt == null) return 0;
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  });
  return logs;
}

/// 解析账单详情中的支付构成；校验失败抛出 [FormatException]。
PaymentBreakdown parsePaymentBreakdown(
  Map<String, dynamic>? body, {
  required String billId,
}) {
  if (body == null || _codeOf(body) != 0) {
    throw const FormatException('支付明细获取失败，请重试');
  }
  final data = body['data'];
  final bill = data is Map ? data['bill'] : null;
  if (bill is! Map) {
    throw const FormatException('支付明细暂不可用，请重试');
  }
  final billMap = _stringKeyMap(bill);
  final actualId = _stringOf(billMap['id']);
  if (actualId != billId ||
      _intOf(billMap['type']) != 91 ||
      _intOf(billMap['cata']) != 6 ||
      _intOf(billMap['status']) != 3) {
    throw const FormatException('支付明细暂不可用，请重试');
  }

  // 与 life-798 一致：缺失的金额字段按 0 处理（积分抵扣单的 payment 可能缺省），
  // 但显式出现的负数或非数字仍视为异常。
  final payment = _amountOrZero(billMap['payment']);
  final mk = billMap['mk'];
  final gift = _amountOrZero(mk is Map ? mk['olGift'] : null);
  final promo = billMap['promo'];
  final hasScoreDiscount = promo is Map && _intOf(promo['type']) == 4;
  final discount = hasScoreDiscount
      ? _amountOrZero(billMap['discount'])
      : 0.0;
  if (payment == null ||
      gift == null ||
      discount == null ||
      gift > payment + 0.000001) {
    throw const FormatException('支付明细金额异常，请稍后重试');
  }

  final parts = <PaymentPart>[];
  final paymentMilli = (payment * 1000).round();
  final giftMilli = (gift * 1000).round();
  if (gift > 0) {
    parts.add(PaymentPart(label: '钱包礼品金', value: formatUsageYuan(giftMilli)));
  }
  final remainingMilli = paymentMilli - giftMilli;
  if (remainingMilli > 0) {
    parts.add(
      PaymentPart(
        label: gift > 0 ? '其他金额支付' : '金额支付（渠道未标明）',
        value: formatUsageYuan(remainingMilli),
      ),
    );
  }
  final discountMilli = (discount * 1000).round();
  if (discountMilli > 0) {
    parts.add(
      PaymentPart(
        label: '积分抵扣',
        value: '$discountMilli 积分 · ${formatUsageYuan(discountMilli)}',
      ),
    );
  }

  return PaymentBreakdown(
    totalMilli: paymentMilli + discountMilli,
    parts: parts,
  );
}

/// 积分现金等值：1000 积分 = ¥1.00，保留两位小数并加 `≈`。
String scoreMoneyText(int score) => '≈${formatUsageYuan(score)}';

/// 记录页使用的时间格式：`MM-dd HH:mm`。
String formatShortDateTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

/// 按当前设置估算一条花费（毫元）的水量文字。
String estimateWaterText(int totalMilli, WaterEstimate estimate) =>
    formatEstimatedWater(estimate.waterMillilitresForMilli(totalMilli));

int? _readScore(Map<String, dynamic> item, Map<String, dynamic> data) {
  if (data.containsKey('spend')) return _intOf(data['spend']);
  for (final key in const [
    'score',
    'spend',
    'changeScore',
    'change_score',
    'amount',
    'value',
    'num',
    'points',
  ]) {
    if (item.containsKey(key)) return _intOf(item[key]);
  }
  for (final key in const [
    'score',
    'spend',
    'changeScore',
    'change_score',
    'amount',
    'value',
    'num',
    'points',
  ]) {
    if (data.containsKey(key)) return _intOf(data[key]);
  }
  return null;
}

bool _readIncome(Map<String, dynamic> item, Map<String, dynamic> data, int score) {
  final type = _intOf(item['type']) ?? _intOf(data['type']);
  final src = _intOf(item['src']);
  if (type == 107 || data.containsKey('spend')) return false;
  if (type == 101 || src == 101) return true;

  final explicit = _directionText(item, data);
  if (explicit != null) {
    final text = explicit.toLowerCase();
    const expenseWords = [
      '消费',
      '使用',
      '扣',
      '支出',
      '兑换',
      'water',
      'pay',
      'cost',
      'consume',
      'decrease',
    ];
    const incomeWords = [
      '获得',
      '收入',
      '增加',
      '签到',
      '任务',
      '广告',
      'gain',
      'income',
      'increase',
      'add',
    ];
    if (expenseWords.any(text.contains)) return false;
    if (incomeWords.any(text.contains)) return true;
  }
  return score >= 0;
}

String? _directionText(Map<String, dynamic> item, Map<String, dynamic> data) {
  const keys = [
    'msg',
    'direction',
    'typeName',
    'scene',
    'bizType',
    'name',
    'title',
    'desc',
    'remark',
    'memo',
  ];
  for (final key in keys) {
    final value = _stringOf(item[key]);
    if (value != null) return value;
  }
  for (final key in [...keys, 'adId', 'adName']) {
    final value = _stringOf(data[key]);
    if (value != null) return value;
  }
  return null;
}

String _readTitle(
  Map<String, dynamic> item,
  Map<String, dynamic> data,
  int points,
) {
  switch (_intOf(item['type']) ?? _intOf(data['type'])) {
    case 107:
      return '接水积分消费';
    case 105:
      return '积分兑换';
    case 106:
      return '积分抽奖';
  }
  const keys = ['msg', 'name', 'title', 'desc', 'remark', 'memo', 'typeName'];
  for (final key in keys) {
    final value = _stringOf(item[key]);
    if (value != null) return _cleanText(value);
  }
  for (final key in [...keys, 'adName', 'adId']) {
    final value = _stringOf(data[key]);
    if (value != null) return _cleanText(value);
  }
  return points >= 0 ? '积分获得' : '积分使用';
}

String _cleanText(String raw) {
  var text = raw.replaceAll('&amp;', '&').replaceAll('amp;', '');
  try {
    text = Uri.decodeComponent(text);
  } catch (_) {
    // 保留原文本；非法百分号编码不应让整页失败。
  }
  return text.trim();
}

DateTime? _timeOf(Map<String, dynamic> item) {
  final raw = _intOf(item['ctime']) ?? _intOf(item['utime']);
  if (raw == null || raw <= 0) return null;
  final millis = raw < 10000000000 ? raw * 1000 : raw;
  return DateTime.fromMillisecondsSinceEpoch(millis);
}

int _codeOf(Map<String, dynamic> body) {
  final code = _intOf(body['code']);
  return code ?? -999;
}

double? _nonNegativeDouble(Object? value) {
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  if (parsed == null || !parsed.isFinite || parsed < 0) return null;
  return parsed;
}

/// 缺失或空字符串按 0 处理；显式出现的非法值仍返回 null。
double? _amountOrZero(Object? value) {
  if (value == null) return 0;
  if (value is String && value.trim().isEmpty) return 0;
  return _nonNegativeDouble(value);
}

Map<String, dynamic> _stringKeyMap(Map<dynamic, dynamic> value) =>
    value.map((key, value) => MapEntry('$key', value));

int? _intOf(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

String? _stringOf(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
