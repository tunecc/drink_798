import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/utils/account_prefs_keys.dart';

void main() {
  group('AccountPrefsKeys', () {
    test('unscoped keys equal the legacy names', () {
      const keys = AccountPrefsKeys(null);

      expect(keys.key('default_device_id'), 'default_device_id');
      expect(keys.note('dev-1'), 'device_note_dev-1');
      expect(keys.notePrefix, 'device_note_');
    });

    test('empty account id falls back to the legacy names', () {
      const keys = AccountPrefsKeys('');

      expect(keys.key('device_order'), 'device_order');
      expect(keys.note('dev-1'), 'device_note_dev-1');
    });

    test('scoped keys use account:<id>:<name>', () {
      const keys = AccountPrefsKeys('a1');

      expect(keys.key('default_device_id'), 'account:a1:default_device_id');
      expect(keys.key('device_order'), 'account:a1:device_order');
    });

    test('device notes use the scoped device_note prefix', () {
      const keys = AccountPrefsKeys('a1');

      expect(keys.note('dev-1'), 'account:a1:device_note_dev-1');
      expect(keys.notePrefix, 'account:a1:device_note_');
    });
  });
}
