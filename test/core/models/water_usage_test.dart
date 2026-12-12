import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/water_usage.dart';

Map<String, dynamic> _bill({
  String id = 'bill-1',
  int type = 91,
  int status = 3,
  Object? cata = 6,
  double payment = 0.12,
  int utime = 1765500000,
  String deviceName = '1栋101',
  String deviceId = 'dev-1',
  bool includeTime = true,
}) {
  return {
    'id': id,
    'type': type,
    'status': status,
    if (cata != null) 'cata': cata,
    'payment': payment,
    if (includeTime) 'utime': utime,
    'dev': {'id': deviceId, 'name': deviceName},
  };
}

Map<String, dynamic> _scoreRecord({
  Object? type = 107,
  String? sn = 'bill-1',
  int spend = 200,
  String id = 'score-1',
}) {
  return {
    'id': id,
    if (type != null) 'type': type,
    'data': {'sn': sn, 'spend': spend},
  };
}

void main() {
  group('parseWaterBillEntry', () {
    test('parses a completed water bill and converts yuan to milli', () {
      final entry = parseWaterBillEntry(_bill(payment: 0.12));

      expect(entry, isNotNull);
      expect(entry!.billId, 'bill-1');
      expect(entry.deviceId, 'dev-1');
      expect(entry.deviceName, '1栋101');
      expect(entry.walletMilli, 120);
      expect(entry.occurredAt.year, greaterThan(2000));
    });

    test('accepts a missing cata but rejects other cata', () {
      expect(parseWaterBillEntry(_bill(cata: null)), isNotNull);
      expect(parseWaterBillEntry(_bill(cata: 7)), isNull);
    });

    test('rejects unfinished, non-water, duplicate and undated records', () {
      expect(parseWaterBillEntry(_bill(status: 1)), isNull);
      expect(parseWaterBillEntry(_bill(type: 90)), isNull);
      expect(parseWaterBillEntry(_bill(includeTime: false)), isNull);
      expect(parseWaterBillEntry(_bill(utime: 0)), isNull);
    });

    test('normalizes second and millisecond timestamps', () {
      final seconds = parseWaterBillEntry(_bill(utime: 1765500000))!;
      final millis = parseWaterBillEntry(_bill(utime: 1765500000000))!;

      expect(seconds.occurredAt, millis.occurredAt);
    });

    test('sorts newest first and keeps the first duplicate id', () {
      final records = parseWaterBillPage([
        _bill(id: 'old', utime: 1765500000, deviceName: 'old'),
        _bill(id: 'new', utime: 1765600000, deviceName: 'new'),
        _bill(id: 'new', utime: 1765700000, deviceName: 'newer duplicate'),
        _bill(id: 'bad', status: 1),
      ]);

      expect(records.map((e) => e.billId), ['new', 'old']);
      expect(records.first.deviceName, 'newer duplicate');
    });
  });

  group('scoreSpendByBillId', () {
    test('extracts type 107 spend keyed by bill sn', () {
      final spends = scoreSpendByBillId([
        _scoreRecord(sn: 'bill-1', spend: 200),
        _scoreRecord(id: 'score-2', sn: 'bill-2', spend: 320),
      ]);

      expect(spends, {'bill-1': 200, 'bill-2': 320});
    });

    test('ignores non-consumption records and zero spend', () {
      final spends = scoreSpendByBillId([
        _scoreRecord(type: 101, spend: 500),
        _scoreRecord(type: null, spend: 500),
        _scoreRecord(spend: 0),
        _scoreRecord(sn: '', spend: 100),
      ]);

      expect(spends, isEmpty);
    });

    test('does not double count a duplicated record identity', () {
      final spends = scoreSpendByBillId([
        _scoreRecord(id: 'same', sn: 'bill-1', spend: 200),
        _scoreRecord(id: 'same', sn: 'bill-1', spend: 200),
      ]);

      expect(spends, {'bill-1': 200});
    });

    test('sums distinct records for the same bill', () {
      final spends = scoreSpendByBillId([
        _scoreRecord(id: 'a', sn: 'bill-1', spend: 200),
        _scoreRecord(id: 'b', sn: 'bill-1', spend: 100),
      ]);

      expect(spends, {'bill-1': 300});
    });
  });

  group('mergeWaterUsageRecords', () {
    test('total is wallet plus score deduction', () {
      final records = mergeWaterUsageRecords(
        [parseWaterBillEntry(_bill(payment: 0.12))!],
        {'bill-1': 200},
      );

      expect(records.single.walletMilli, 120);
      expect(records.single.scorePoints, 200);
      expect(records.single.totalMilli, 320);
      expect(records.single.waterMillilitres, 1000);
    });

    test('score-only bill keeps its score value', () {
      final records = mergeWaterUsageRecords(
        [parseWaterBillEntry(_bill(payment: 0))!],
        {'bill-1': 320},
      );

      expect(records.single.totalMilli, 320);
      expect(records.single.totalMilli, isNot(0));
    });

    test('missing score record falls back to wallet only', () {
      final records = mergeWaterUsageRecords([
        parseWaterBillEntry(_bill(payment: 0.35))!,
      ], const {});

      expect(records.single.scorePoints, 0);
      expect(records.single.totalMilli, 350);
    });
  });

  group('summarizeWaterUsage', () {
    final now = DateTime(2026, 12, 12, 12);

    WaterBillEntry entry(String id, DateTime at, {double payment = 0.16}) {
      return parseWaterBillEntry({
        'id': id,
        'type': 91,
        'status': 3,
        'cata': 6,
        'payment': payment,
        'utime': at.millisecondsSinceEpoch ~/ 1000,
        'dev': {'id': 'dev', 'name': 'device'},
      })!;
    }

    test('groups by local today, month and year', () {
      final records = mergeWaterUsageRecords([
        entry('today', DateTime(2026, 12, 12, 9)),
        entry('month', DateTime(2026, 12, 1)),
        entry('year', DateTime(2026, 1, 1)),
        entry('old', DateTime(2025, 12, 31)),
      ], const {});

      final summary = summarizeWaterUsage(records, now);

      expect(summary.recordCount, 4);
      expect(summary.today.totalMilli, 160);
      expect(summary.month.totalMilli, 320);
      expect(summary.year.totalMilli, 480);
      expect(summary.today.waterMillilitres, 500);
      expect(summary.month.waterMillilitres, 1000);
    });

    test('does not count a record before the first day of the month', () {
      final records = mergeWaterUsageRecords([
        entry('before', DateTime(2026, 11, 30, 23, 59)),
        entry('after', DateTime(2026, 12, 1, 0, 0)),
      ], const {});

      final summary = summarizeWaterUsage(records, now);

      expect(summary.month.totalMilli, 160);
    });

    test('empty records produce zero buckets', () {
      final summary = summarizeWaterUsage(const [], now);

      expect(summary.recordCount, 0);
      expect(summary.today.totalMilli, 0);
      expect(summary.month.totalMilli, 0);
      expect(summary.year.totalMilli, 0);
      expect(summary.today.waterMillilitres, 0);
    });
  });

  group('formatting', () {
    test('money uses two decimals', () {
      expect(formatUsageYuan(0), '¥0.00');
      expect(formatUsageYuan(120), '¥0.12');
      expect(formatUsageYuan(320), '¥0.32');
      expect(formatUsageYuan(3125), '¥3.13');
    });

    test('water below one litre rounds to the nearest 10 ml', () {
      expect(formatUsageWater(0), '0 ml');
      expect(formatUsageWater(160), '160 ml');
      expect(formatUsageWater(500), '500 ml');
      expect(formatUsageWater(994), '990 ml');
      expect(formatUsageWater(999), '1.0 L');
    });

    test('water at one litre or more uses litres with one decimal', () {
      expect(formatUsageWater(1000), '1.0 L');
      expect(formatUsageWater(3125), '3.1 L');
      expect(formatUsageWater(4687), '4.7 L');
    });

    test('date time is stable and sortable', () {
      expect(
        formatUsageDateTime(DateTime(2026, 1, 2, 3, 4)),
        '2026-01-02 03:04',
      );
    });
  });
}
