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

  group('tokenFingerprint', () {
    test('keeps the length and the masked token', () {
      expect(
        tokenFingerprint('abcdefghijklmnopqrstuvwxyz123456'),
        'len=32 abcd****3456',
      );
    });

    test('marks an empty token explicitly', () {
      expect(tokenFingerprint(''), 'empty');
    });
  });

  group('maskIdentifier', () {
    test('keeps only the last four characters', () {
      expect(maskIdentifier('123456789'), '****6789');
      expect(maskIdentifier('uid-abcdef'), '****cdef');
    });

    test('fully masks short or empty identifiers', () {
      expect(maskIdentifier('1234'), '****');
      expect(maskIdentifier('  '), '-');
    });
  });
}
