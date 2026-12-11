import 'package:drink_water_app/core/utils/score_money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatScoreMoney', () {
    test('converts 1000 points to one yuan', () {
      expect(formatScoreMoney(1000), '≈¥1.00');
    });

    test('keeps two decimals for fractional yuan', () {
      expect(formatScoreMoney(2380), '≈¥2.38');
    });

    test('shows zero instead of hiding an empty balance', () {
      expect(formatScoreMoney(0), '≈¥0.00');
    });

    test('rounds to the nearest cent', () {
      expect(formatScoreMoney(999), '≈¥1.00');
    });

    test('keeps the leading zero below one yuan', () {
      expect(formatScoreMoney(100), '≈¥0.10');
    });
  });
}
