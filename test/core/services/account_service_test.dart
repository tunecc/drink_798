import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_service.dart';
import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';

class _FakeProbeApi extends DrinkApiService {
  _FakeProbeApi(this.results) : super.test();

  final Map<String, TokenProbeResult> results;
  final List<String> probed = [];

  @override
  Future<TokenProbeResult> probeToken(String token) async {
    probed.add(token);
    return results[token] ??
        const TokenProbeResult.failure(
          TokenProbeFailure.rejected,
          message: 'unknown token',
        );
  }
}

Account _account({
  required String id,
  String uid = '',
  String phone = '',
  String name = '',
  required String token,
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: uid,
    phone: phone,
    name: name,
    token: token,
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

Future<AccountStore> _seededStore(List<Account> accounts, String? currentId) async {
  final store = AccountStore();
  await store.load();
  if (accounts.isNotEmpty) {
    await store.replaceAll(accounts, currentId: currentId);
  }
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AccountService', () {
    test('imports one accepted token and makes it current', () async {
      final store = await _seededStore([], null);
      final api = _FakeProbeApi({
        'main-token': const TokenProbeResult.valid(
          uid: 'u1',
          phone: '13800000000',
          name: 'Alice',
        ),
      });
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      final outcome = await service.importInput('main-token');

      expect(outcome.savedCount, 1);
      expect(service.accounts, hasLength(1));
      expect(service.current!.token, 'main-token');
      expect(service.current!.uid, 'u1');
      expect(api.activeToken, 'main-token');
      expect(service.sessionEpoch, 1);
    });

    test('saves only accepted lines from a mixed batch in one store write', () async {
      final store = await _seededStore([], null);
      final api = _FakeProbeApi({
        'good-token': const TokenProbeResult.valid(
          uid: 'u1',
          phone: '13800000000',
        ),
        'bad-token': const TokenProbeResult.failure(
          TokenProbeFailure.rejected,
          message: 'Token 无效或已过期',
        ),
      });
      final service = AccountService(store: store, apiService: api);
      await service.initialize();
      final before = store.writeCount;

      final outcome = await service.importInput('good-token\nbad-token');

      expect(outcome.savedCount, 1);
      expect(outcome.errors.join(' '), contains('Line 2'));
      expect(outcome.errors.join(' '), contains('Token 无效或已过期'));
      expect(service.accounts, hasLength(1));
      expect(service.current!.token, 'good-token');
      expect(store.writeCount, before + 1);
    });

    test('skips a token already stored without probing', () async {
      final existing = _account(
        id: 'a1',
        uid: 'u1',
        token: 'existing-token',
      );
      final store = await _seededStore([existing], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      final outcome = await service.importInput('existing-token');

      expect(outcome.savedCount, 0);
      expect(outcome.notices.join(' '), contains('already'));
      expect(api.probed, isEmpty);
      expect(service.accounts, hasLength(1));
    });

    test('switching updates the current id, credentials, and session epoch', () async {
      final first = _account(id: 'a1', token: 'token-a');
      final second = _account(id: 'b1', token: 'token-b');
      final store = await _seededStore([first, second], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      expect(await service.switchTo('b1'), isTrue);

      expect(service.currentAccountId, 'b1');
      expect(api.activeToken, 'token-b');
      expect(service.sessionEpoch, 1);
    });

    test('marks an account expired only when the failing token matches', () async {
      final current = _account(id: 'a1', token: 'current-token');
      final other = _account(id: 'b1', token: 'other-token');
      final store = await _seededStore([current, other], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      await service.markExpiredIfCurrent('other-token');
      expect(service.current!.status, AccountStatus.active);

      await service.markExpiredIfCurrent('current-token');
      expect(service.current!.status, AccountStatus.expired);
    });

    test('keeps status for rate-limited and unreachable results', () async {
      final current = _account(id: 'a1', token: 'token-a');
      final store = await _seededStore([current], 'a1');
      final api = _FakeProbeApi({
        'token-a': const TokenProbeResult.failure(
          TokenProbeFailure.rateLimited,
          message: 'too many',
        ),
      });
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      final limited = await service.recheck('a1');
      expect(limited.valid, isFalse);
      expect(service.current!.status, AccountStatus.active);

      api.results['token-a'] = const TokenProbeResult.failure(
        TokenProbeFailure.unreachable,
        message: 'offline',
      );
      final offline = await service.recheck('a1');
      expect(offline.valid, isFalse);
      expect(service.current!.status, AccountStatus.active);
    });

    test('recheck moves valid to active and rejected to expired', () async {
      final expired = _account(
        id: 'a1',
        token: 'token-a',
        status: AccountStatus.expired,
      );
      final store = await _seededStore([expired], 'a1');
      final api = _FakeProbeApi({
        'token-a': const TokenProbeResult.valid(
          uid: 'u1',
          phone: '13800000000',
          name: 'Alice',
        ),
      });
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      final valid = await service.recheck('a1');
      expect(valid.valid, isTrue);
      expect(service.current!.status, AccountStatus.active);
      expect(service.current!.name, 'Alice');

      api.results['token-a'] = const TokenProbeResult.failure(
        TokenProbeFailure.rejected,
        message: 'rejected',
      );
      final rejected = await service.recheck('a1');
      expect(rejected.valid, isFalse);
      expect(service.current!.status, AccountStatus.expired);
    });

    test('deletes the current account and falls back to the first remaining', () async {
      final first = _account(id: 'a1', token: 'token-a');
      final second = _account(id: 'b1', token: 'token-b');
      final store = await _seededStore([first, second], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      expect(await service.delete('a1'), isTrue);
      expect(service.currentAccountId, 'b1');
      expect(api.activeToken, 'token-b');
      expect(service.sessionEpoch, 1);
    });

    test('a rate-limited batch reports the lines it did not process', () async {
      final store = await _seededStore([], null);
      final api = _FakeProbeApi({
        'first-token': const TokenProbeResult.valid(uid: 'u1'),
        'second-token': const TokenProbeResult.failure(
          TokenProbeFailure.rateLimited,
          message: '请求过于频繁',
        ),
      });
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      final outcome = await service.importInput(
        'first-token\nsecond-token\nthird-token',
      );

      expect(outcome.savedCount, 1);
      expect(service.accounts, hasLength(1));
      expect(api.probed, ['first-token', 'second-token'], reason: '停止后续探测');
      expect(outcome.errors.join('\n'), contains('Line 2'));
      expect(outcome.errors.join('\n'), contains('Line 3'));
      expect(outcome.errors.join('\n'), contains('未处理'));
    });

    test('adopts the token applied by SMS login as the current account', () async {
      final store = await _seededStore([], null);
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();
      api.applyCredentials(uid: 'u-sms', eid: 'e-sms', token: 'sms-token');

      expect(await service.adoptActiveSession(phone: '13800001111'), isTrue);

      expect(service.accounts, hasLength(1));
      expect(service.current!.token, 'sms-token');
      expect(service.current!.uid, 'u-sms');
      expect(service.current!.phone, '13800001111');
      expect(service.current!.status, AccountStatus.active);
      expect(service.sessionEpoch, 1);
    });

    test(
      'adopts SMS credentials taken before a lazy initialize overwrites them',
      () async {
        final stale = _account(id: 'old', uid: 'u-old', token: 'old-token');
        final store = await _seededStore([stale], 'old');
        final api = _FakeProbeApi({});
        final service = AccountService(store: store, apiService: api);
        api.applyCredentials(
          uid: 'u-sms',
          eid: 'e-sms',
          token: 'sms-token',
        );

        expect(await service.adoptActiveSession(phone: '13800002222'), isTrue);

        expect(service.accounts, hasLength(2));
        expect(service.current!.uid, 'u-sms');
        expect(service.current!.token, 'sms-token');
        expect(service.current!.phone, '13800002222');
      },
    );

    test('adopting a returning SMS account updates it in place', () async {
      final existing = _account(
        id: 'a1',
        uid: 'u-sms',
        phone: '1380000000a1',
        token: 'old-token',
      );
      final store = await _seededStore([existing], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();
      api.applyCredentials(uid: 'u-sms', eid: 'e-sms', token: 'fresh-token');

      expect(
        await service.adoptActiveSession(phone: '1380000000a1'),
        isTrue,
      );

      expect(service.accounts, hasLength(1), reason: '同一 uid 不得重复建号');
      expect(service.current!.id, 'a1');
      expect(service.current!.token, 'fresh-token');
      expect(service.current!.eid, 'e-sms');
    });

    test('deleting the last account clears the session and legacy mirror', () async {
      final only = _account(id: 'a1', token: 'token-a');
      final store = await _seededStore([only], 'a1');
      final api = _FakeProbeApi({});
      final service = AccountService(store: store, apiService: api);
      await service.initialize();

      expect(await service.delete('a1'), isTrue);

      expect(service.current, isNull);
      expect(api.activeToken, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AccountStore.legacyLoginKey), isFalse);
      expect(prefs.getString(AccountStore.legacyTokenKey), isNull);
    });
  });
}
