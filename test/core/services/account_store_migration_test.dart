import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/utils/account_prefs_keys.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AccountStore legacy migration', () {
    test('migrates a legacy token into the first account and selects it', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({
          'uid': 'legacy-uid',
          'eid': 'legacy-eid',
          'token': 'legacy-token',
        }),
        AccountStore.legacyLoginKey: true,
      });

      final store = AccountStore();
      await store.load();

      expect(store.accounts, hasLength(1));
      expect(store.currentAccountId, store.accounts.single.id);
      expect(store.currentAccount!.token, 'legacy-token');
      expect(store.currentAccount!.uid, 'legacy-uid');
      expect(store.currentAccount!.eid, 'legacy-eid');
      expect(store.currentAccount!.status, AccountStatus.active);
    });

    test('migrates a device legacy token into appToken', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({
          'uid': 'legacy-uid',
          'token': 'device-token',
          'isApp': true,
        }),
        AccountStore.legacyLoginKey: true,
      });

      final store = AccountStore();
      await store.load();

      expect(store.accounts, hasLength(1));
      expect(store.currentAccount!.token, isEmpty);
      expect(store.currentAccount!.appToken, 'device-token');
    });

    test('mirrors a device-only current account with isApp', () async {
      SharedPreferences.setMockInitialValues({});
      final store = AccountStore();
      await store.load();
      await store.replaceAll([
        Account(
          id: 'a1',
          uid: 'u1',
          token: '',
          appToken: 'device-token',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ], currentId: 'a1');

      final prefs = await SharedPreferences.getInstance();
      final mirrored = jsonDecode(
        prefs.getString(AccountStore.legacyTokenKey)!,
      );
      expect(mirrored['token'], 'device-token');
      expect(mirrored['isApp'], isTrue);
    });

    test('does not create a second account when the store already exists', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({'token': 'legacy-token'}),
      });

      final first = AccountStore();
      await first.load();
      expect(first.accounts, hasLength(1));

      final second = AccountStore();
      await second.load();

      expect(second.accounts, hasLength(1));
      expect(second.currentAccount!.token, 'legacy-token');
    });

    test('starts empty when neither the store nor a legacy token exists', () async {
      final store = AccountStore();
      await store.load();

      expect(store.accounts, isEmpty);
      expect(store.currentAccountId, isNull);
    });

    test('mirrors the current token and login flag into the legacy keys', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({
          'uid': 'u1',
          'eid': 'e1',
          'token': 'first-token',
        }),
        AccountStore.legacyLoginKey: true,
      });

      final store = AccountStore();
      await store.load();

      final prefs = await SharedPreferences.getInstance();
      final mirrored = jsonDecode(prefs.getString(AccountStore.legacyTokenKey)!);
      expect(mirrored['uid'], 'u1');
      expect(mirrored['eid'], 'e1');
      expect(mirrored['token'], 'first-token');
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);

      final second = Account(
        id: 'second',
        token: 'second-token',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      await store.replaceAll(
        [...store.accounts, second],
        currentId: 'second',
      );

      final switched = jsonDecode(prefs.getString(AccountStore.legacyTokenKey)!);
      expect(switched['token'], 'second-token');

      await store.delete('second');
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);

      await store.delete(store.accounts.single.id);
      expect(prefs.getBool(AccountStore.legacyLoginKey), isFalse);
      expect(prefs.getString(AccountStore.legacyTokenKey), isNull);
    });

    test('copies global device preferences into the migrated account namespace', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({'token': 'legacy-token'}),
        'last_selected_device_id': '101',
        'default_device_id': '102',
        'device_order': ['102', '101'],
        'device_list_layout': 'grid',
        'device_note_101': 'kitchen',
      });

      final store = AccountStore();
      await store.load();
      final accountId = store.currentAccountId!;
      final keys = AccountPrefsKeys(accountId);
      final prefs = await SharedPreferences.getInstance();

      expect(prefs.getString(keys.key('last_selected_device_id')), '101');
      expect(prefs.getString(keys.key('default_device_id')), '102');
      expect(prefs.getStringList(keys.key('device_order')), ['102', '101']);
      expect(prefs.getString(keys.key('device_list_layout')), 'grid');
      expect(prefs.getString(keys.note('101')), 'kitchen');

      // The globals stay as the rollback mirror.
      expect(prefs.getString('last_selected_device_id'), '101');
    });

    test('a wrong-typed note does not discard the migrated account', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({'token': 'legacy-token'}),
        'device_note_101': 42,
      });

      final store = AccountStore();
      await store.load();

      expect(store.accounts, hasLength(1));
      expect(store.currentAccountId, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.get(AccountPrefsKeys(store.currentAccountId!).note('101')),
        isNull,
        reason: 'Wrong type is skipped, not copied or thrown',
      );
    });

    test('keeps the legacy keys when the store write fails', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: jsonEncode({'token': 'legacy-token'}),
        AccountStore.legacyLoginKey: true,
      });

      final store = AccountStore(
        setStringOverride: (key, value) async => false,
      );
      await store.load();

      expect(store.accounts, hasLength(1));
      expect(store.currentAccount!.token, 'legacy-token');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AccountStore.storeKey), isNull);
      expect(prefs.getString(AccountStore.legacyTokenKey), isNotNull);
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
    });
  });
}
