import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AccountStore', () {
    test(
      'round trips accounts and the current id through the versioned JSON document',
      () async {
        final store = AccountStore();
        await store.load();

        final first = Account(
          id: 'a1',
          uid: 'u1',
          eid: 'e1',
          phone: '13800000000',
          name: 'Alice',
          token: 'token-a',
          appToken: 'app-a',
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 2),
        );
        final second = Account(
          id: 'b1',
          token: 'token-b',
          status: AccountStatus.expired,
          createdAt: DateTime.utc(2026, 2, 1),
          updatedAt: DateTime.utc(2026, 2, 2),
        );

        expect(
          await store.replaceAll([first, second], currentId: 'b1'),
          isTrue,
        );

        final reloaded = AccountStore();
        await reloaded.load();

        expect(reloaded.accounts.map((account) => account.id), ['a1', 'b1']);
        expect(reloaded.currentAccountId, 'b1');
        expect(reloaded.currentAccount!.status, AccountStatus.expired);
        expect(reloaded.accounts.first.uid, 'u1');
        expect(reloaded.accounts.first.phone, '13800000000');
        expect(reloaded.accounts.first.appToken, 'app-a');
      },
    );

    test('persists an account that only has a device token', () async {
      final store = AccountStore();
      await store.load();
      final account = Account(
        id: 'a1',
        uid: 'u1',
        phone: '13800000000',
        token: '',
        appToken: 'app-a',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      expect(
        await store.replaceAll([account], currentId: 'a1'),
        isTrue,
      );

      final reloaded = AccountStore();
      await reloaded.load();

      expect(reloaded.accounts, hasLength(1));
      expect(reloaded.currentAccountId, 'a1');
      expect(reloaded.accounts.single.token, isEmpty);
      expect(reloaded.accounts.single.appToken, 'app-a');
    });

    test('falls back to an empty store when the stored document is corrupt', () async {
      SharedPreferences.setMockInitialValues({
        AccountStore.storeKey: 'not-a-json-object',
      });

      final store = AccountStore();
      await store.load();

      expect(store.accounts, isEmpty);
      expect(store.currentAccountId, isNull);
    });

    test('upserts by uid and merges only non-empty fields while keeping the id', () async {
      final store = AccountStore();
      await store.load();

      final original = Account(
        id: 'a1',
        uid: 'u1',
        phone: '13800000000',
        name: 'Original',
        token: 'old-token',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await store.replaceAll([original], currentId: 'a1');

      final incoming = Account(
        id: 'different',
        uid: 'u1',
        name: '',
        token: 'new-token',
        createdAt: DateTime.utc(2026, 3, 1),
        updatedAt: DateTime.utc(2026, 3, 2),
      );

      expect(await store.upsert(incoming), isTrue);

      expect(store.accounts, hasLength(1));
      final merged = store.accounts.single;
      expect(merged.id, 'a1');
      expect(merged.name, 'Original');
      expect(merged.phone, '13800000000');
      expect(merged.token, 'new-token');
    });

    test('upserts by phone when the stored uid is empty', () async {
      final store = AccountStore();
      await store.load();

      final original = Account(
        id: 'a1',
        phone: '13800000000',
        token: 'old-token',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await store.replaceAll([original], currentId: 'a1');

      final incoming = Account(
        id: 'different',
        uid: 'u1',
        phone: '13800000000',
        name: 'Resolved',
        token: 'new-token',
        createdAt: DateTime.utc(2026, 3, 1),
        updatedAt: DateTime.utc(2026, 3, 2),
      );

      expect(await store.upsert(incoming), isTrue);

      expect(store.accounts, hasLength(1));
      expect(store.accounts.single.id, 'a1');
      expect(store.accounts.single.uid, 'u1');
      expect(store.accounts.single.name, 'Resolved');
      expect(store.accounts.single.token, 'new-token');
    });

    test('deletes the current account and selects the first remaining account', () async {
      final store = AccountStore();
      await store.load();

      final accounts = [
        Account(id: 'a1', token: 't1', createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026)),
        Account(id: 'b1', token: 't2', createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026)),
        Account(id: 'c1', token: 't3', createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026)),
      ];
      await store.replaceAll(accounts, currentId: 'b1');

      expect(await store.delete('b1'), isTrue);
      expect(store.accounts.map((account) => account.id), ['a1', 'c1']);
      expect(store.currentAccountId, 'a1');

      expect(await store.delete('a1'), isTrue);
      expect(await store.delete('c1'), isTrue);
      expect(store.currentAccountId, isNull);
      expect(store.accounts, isEmpty);
    });

    test('deleting an account removes only its scoped preferences', () async {
      SharedPreferences.setMockInitialValues({
        'account:a1:default_device_id': '101',
        'account:a1:device_note_101': 'kitchen',
        'account:b1:default_device_id': '102',
        'account:b1:device_note_101': 'office',
      });
      final store = AccountStore();
      await store.load();
      await store.replaceAll(
        [
          Account(
            id: 'a1',
            token: 't1',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
          Account(
            id: 'b1',
            token: 't2',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        ],
        currentId: 'a1',
      );

      expect(await store.delete('a1'), isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.get('account:a1:default_device_id'), isNull);
      expect(prefs.get('account:a1:device_note_101'), isNull);
      expect(prefs.getString('account:b1:default_device_id'), '102');
      expect(prefs.getString('account:b1:device_note_101'), 'office');
    });

    test('keeps the previous snapshot when persistence returns false', () async {
      SharedPreferences.setMockInitialValues({});

      final store = AccountStore(
        setStringOverride: (key, value) async => false,
      );
      await store.load();

      final account = Account(
        id: 'a1',
        token: 'token-a',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

      expect(await store.upsert(account), isFalse);
      expect(store.accounts, isEmpty);
      expect(store.currentAccountId, isNull);
    });
  });
}
