/// 用水历史模型与纯函数。
///
/// 字段语义对照 life-798 已核验的实现：
/// - 饮水账单为 `type=91`、`status=3`、`cata=6`（类目缺失时兼容）。
/// - 积分消费流水为 `type=107`，`data.spend` 为本次消耗积分，`data.sn` 对齐账单 `id`。
/// - 换算固定为 1000 积分 = ¥1.00，即 1 积分 = 1 毫元。
/// - 水量按用户设置的比例估算（默认 ¥0.16 ↔ 500 ml），只用于展示，
///   不参与结算。
library;

import 'water_estimate.dart';

/// 一枚积分对应的毫元数（1000 积分 = ¥1.00）。
const int scoreMilliPerPoint = 1;

/// 水量估算的默认金额（元），保留给旧调用方。
const double waterEstimateAmountYuan = WaterEstimate.defaultAmountYuan;

/// 水量估算的默认容量（毫升），保留给旧调用方。
const double waterEstimateVolumeMl = WaterEstimate.defaultVolumeMl;

/// 一条已完成的接水账单（尚未合并积分抵扣）。
class WaterBillEntry {
  const WaterBillEntry({
    required this.billId,
    required this.occurredAt,
    required this.deviceId,
    required this.deviceName,
    required this.walletMilli,
  });

  final String billId;
  final DateTime occurredAt;
  final String? deviceId;
  final String deviceName;

  /// 钱包实付，单位毫元。
  final int walletMilli;
}

/// 合并积分抵扣后的用水记录。
class WaterUsageRecord {
  const WaterUsageRecord({
    required this.billId,
    required this.occurredAt,
    required this.deviceId,
    required this.deviceName,
    required this.walletMilli,
    required this.scorePoints,
    required this.totalMilli,
  });

  final String billId;
  final DateTime occurredAt;
  final String? deviceId;
  final String deviceName;

  /// 钱包实付，单位毫元。
  final int walletMilli;

  /// 本次积分抵扣点数。
  final int scorePoints;

  /// 总花费，单位毫元；1 积分按 1 毫元计入。
  final int totalMilli;

  int get waterMillilitres => waterMillilitresForMilli(totalMilli);

  /// 按当前设置的比例计算估算毫升。
  int waterMillilitresFor(WaterEstimate estimate) =>
      estimate.waterMillilitresForMilli(totalMilli);
}

/// 一个时间范围的用水汇总。
class WaterUsageBucket {
  const WaterUsageBucket({
    required this.totalMilli,
    required this.waterMillilitres,
  });

  final int totalMilli;
  final int waterMillilitres;
}

/// 今日/本月/本年汇总。
class WaterUsageSummary {
  const WaterUsageSummary({
    required this.today,
    required this.month,
    required this.year,
    required this.recordCount,
  });

  final WaterUsageBucket today;
  final WaterUsageBucket month;
  final WaterUsageBucket year;
  final int recordCount;

  bool get isEmpty => recordCount == 0;
}

/// 解析一条账单；不是已完成饮水账单、金额异常或没有有效时间时返回 null。
WaterBillEntry? parseWaterBillEntry(Map<String, dynamic> record) {
  if (_intOf(record['type']) != 91) return null;
  if (_intOf(record['status']) != 3) return null;
  final cata = record['cata'];
  if (cata != null && _intOf(cata) != 6) return null;

  final billId = _billIdOf(record);
  if (billId == null) return null;

  final occurredAt = _occurredAtOf(record);
  if (occurredAt == null) return null;

  final payment = record['payment'];
  final walletMilli = payment == null ? 0 : _milliOf(payment);
  if (walletMilli == null) return null;

  final dev = record['dev'];
  final devMap = dev is Map ? dev : null;
  final deviceId =
      _stringOf(devMap?['id']) ??
      _stringOf(record['did']) ??
      _stringOf(record['deviceId']) ??
      _stringOf(record['device_id']);
  final deviceName =
      _stringOf(devMap?['name']) ?? _stringOf(record['deviceName']) ?? '未知设备';

  return WaterBillEntry(
    billId: billId,
    occurredAt: occurredAt,
    deviceId: deviceId,
    deviceName: deviceName,
    walletMilli: walletMilli,
  );
}

/// 解析一页账单，过滤非饮水记录、按时间倒序并按账单 ID 去重。
List<WaterBillEntry> parseWaterBillPage(List<Map<String, dynamic>> records) {
  final parsed =
      records.map(parseWaterBillEntry).whereType<WaterBillEntry>().toList()
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  final seen = <String>{};
  return [
    for (final entry in parsed)
      if (seen.add(entry.billId)) entry,
  ];
}

/// 从积分消费流水中提取“账单 ID → 积分消耗”。
///
/// 只接受 `type=107` 且消耗大于零的记录；同一记录 ID 重复出现时只计一次，
/// 不同记录指向同一账单时累加。
Map<String, int> scoreSpendByBillId(List<Map<String, dynamic>> records) {
  final result = <String, int>{};
  final seen = <String>{};

  for (final record in records) {
    final data = record['data'];
    final dataMap = data is Map ? data : null;
    final type = _intOf(record['type']) ?? _intOf(dataMap?['type']);
    if (type != 107) continue;

    final spend =
        _nonZeroIntOf(dataMap?['spend']) ??
        _nonZeroIntOf(record['spend']) ??
        _nonZeroIntOf(dataMap?['score']) ??
        _nonZeroIntOf(record['score']) ??
        _nonZeroIntOf(dataMap?['changeScore']) ??
        _nonZeroIntOf(record['changeScore']) ??
        _nonZeroIntOf(dataMap?['amount']) ??
        _nonZeroIntOf(record['amount']);
    if (spend == null) continue;

    final billId =
        _stringOf(dataMap?['sn']) ??
        _stringOf(record['sn']) ??
        _stringOf(record['billId']) ??
        _stringOf(record['bill_id']);
    if (billId == null) continue;

    final identity = _recordIdentityOf(record);
    if (!seen.add(identity)) continue;
    result[billId] = (result[billId] ?? 0) + spend.abs();
  }

  return result;
}

/// 合并账单与积分消费，输出倒序记录。
List<WaterUsageRecord> mergeWaterUsageRecords(
  List<WaterBillEntry> bills,
  Map<String, int> scoreSpendByBill,
) {
  final records =
      bills.map((bill) {
          final scorePoints = scoreSpendByBill[bill.billId] ?? 0;
          return WaterUsageRecord(
            billId: bill.billId,
            occurredAt: bill.occurredAt,
            deviceId: bill.deviceId,
            deviceName: bill.deviceName,
            walletMilli: bill.walletMilli,
            scorePoints: scorePoints,
            totalMilli: bill.walletMilli + scorePoints * scoreMilliPerPoint,
          );
        }).toList()
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  return records;
}

/// 按本地时区把记录汇总为今日、本月、本年。
///
/// [estimate] 为当前水量估算设置；缺省保持 ¥0.16 ↔ 500 ml。
WaterUsageSummary summarizeWaterUsage(
  List<WaterUsageRecord> records,
  DateTime now, {
  WaterEstimate estimate = const WaterEstimate(),
}) {
  var todayMilli = 0;
  var monthMilli = 0;
  var yearMilli = 0;

  for (final record in records) {
    final at = record.occurredAt;
    if (at.year != now.year) continue;
    yearMilli += record.totalMilli;
    if (at.month != now.month) continue;
    monthMilli += record.totalMilli;
    if (at.day != now.day) continue;
    todayMilli += record.totalMilli;
  }

  return WaterUsageSummary(
    today: WaterUsageBucket(
      totalMilli: todayMilli,
      waterMillilitres: estimate.waterMillilitresForMilli(todayMilli),
    ),
    month: WaterUsageBucket(
      totalMilli: monthMilli,
      waterMillilitres: estimate.waterMillilitresForMilli(monthMilli),
    ),
    year: WaterUsageBucket(
      totalMilli: yearMilli,
      waterMillilitres: estimate.waterMillilitresForMilli(yearMilli),
    ),
    recordCount: records.length,
  );
}

/// 毫元按默认比例（¥0.16 ↔ 500 ml）换算为估算毫升。
int waterMillilitresForMilli(int totalMilli) =>
    const WaterEstimate().waterMillilitresForMilli(totalMilli);

/// 毫元格式化为 `¥x.xx`，按分四舍五入。
String formatUsageYuan(int milli) {
  final cents = (milli / 10).round();
  final sign = cents < 0 ? '-' : '';
  final absolute = cents.abs();
  return '$sign¥${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
}

/// 估算水量：不足 1 L 取整到 10 ml，达到 1 L 用 L 保留一位小数。
String formatUsageWater(int millilitres) => formatEstimatedWater(millilitres);

/// 记录时间格式：`yyyy-MM-dd HH:mm`。
String formatUsageDateTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

String? _billIdOf(Map<String, dynamic> record) {
  for (final key in const ['id', 'billId', 'bill_id', 'orderId', 'sn']) {
    final value = _stringOf(record[key]);
    if (value != null) return value;
  }
  return null;
}

DateTime? _occurredAtOf(Map<String, dynamic> record) {
  final raw = _intOf(record['utime']) ?? _intOf(record['ctime']);
  if (raw == null || raw <= 0) return null;
  final millis = raw < 10000000000 ? raw * 1000 : raw;
  return DateTime.fromMillisecondsSinceEpoch(millis);
}

String _recordIdentityOf(Map<String, dynamic> record) {
  for (final key in const ['id', 'sid', 'serialNo', 'orderId', 'bizId']) {
    final value = _stringOf(record[key]);
    if (value != null) return '$key:$value';
  }
  return record.toString();
}

String? _stringOf(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int? _intOf(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

int? _nonZeroIntOf(Object? value) {
  final parsed = _intOf(value);
  return parsed == null || parsed == 0 ? null : parsed;
}

int? _milliOf(Object? value) {
  final amount = value is num ? value.toDouble() : double.tryParse('$value');
  if (amount == null || !amount.isFinite || amount < 0) return null;
  return (amount * 1000).round();
}
