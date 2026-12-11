import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/utils/account_display.dart';

void main() {
  group('maskToken', () {
    test('keeps the first and last four characters', () {
      expect(maskToken('abcdefghijkl'), 'abcd****ijkl');
      expect(maskToken('123456789'), '1234****6789');
    });

    test('fully masks values of eight characters or fewer', () {
      expect(maskToken('short'), '****');
      expect(maskToken('12345678'), '****');
      expect(maskToken(''), '****');
    });
  });
}
