import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/token_import_resolver.dart';

Account _account({
  required String id,
  String uid = '',
  String phone = '',
  String name = '',
  String token = '',
  String appToken = '',
  AccountStatus status = AccountStatus.active,
}) {
  final time = DateTime.utc(2026, 1, 1);
  return Account(
    id: id,
    uid: uid,
    phone: phone,
    name: name,
    token: token,
    appToken: appToken,
    status: status,
    createdAt: time,
    updatedAt: time,
  );
}

TokenCandidate _candidate({
  int line = 1,
  String phone = '',
  required String mainToken,
  String appToken = '',
}) {
  return TokenCandidate(
    lineNumber: line,
    raw: mainToken,
    phone: phone,
    mainToken: mainToken,
    appToken: appToken,
  );
}

ParsedTokenInput _parsed(List<TokenCandidate> candidates) {
  return ParsedTokenInput(candidates: candidates, errors: const []);
}

void main() {
  group('TokenImportResolver', () {
    test('merges a valid import into the account with the same uid and keeps its id', () {
      final existing = _account(
        id: 'a1',
        uid: 'u1',
        phone: '13800000000',
        name: 'Old',
        token: 'old-token',
      );
      final candidate = _candidate(phone: '13800000000', mainToken: 'new-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: [existing],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(
              uid: 'u1',
              phone: '13800000000',
              name: 'New',
            ),
          ),
        ],
        currentId: 'a1',
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.savedCount, 1);
      expect(resolved.accounts, hasLength(1));
      expect(resolved.accounts.single.id, 'a1');
      expect(resolved.accounts.single.token, 'new-token');
      expect(resolved.accounts.single.name, 'New');
      expect(resolved.currentId, 'a1');
      expect(resolved.notices.join(' '), contains('merged'));
    });

    test('matches by phone when the stored account has no uid', () {
      final existing = _account(
        id: 'a1',
        phone: '13800000000',
        token: 'old-token',
      );
      final candidate = _candidate(phone: '13800000000', mainToken: 'new-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: [existing],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(
              uid: 'u1',
              phone: '13800000000',
            ),
          ),
        ],
        currentId: 'a1',
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, hasLength(1));
      expect(resolved.accounts.single.id, 'a1');
      expect(resolved.accounts.single.uid, 'u1');
      expect(resolved.accounts.single.token, 'new-token');
    });

    test('a matched import revives an expired account in place', () {
      final expired = _account(
        id: 'a1',
        uid: 'u1',
        token: 'old-token',
        status: AccountStatus.expired,
      );
      final candidate = _candidate(mainToken: 'new-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: [expired],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(uid: 'u1'),
          ),
        ],
        currentId: 'a1',
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, hasLength(1));
      expect(resolved.accounts.single.id, 'a1');
      expect(resolved.accounts.single.token, 'new-token');
      expect(resolved.accounts.single.status, AccountStatus.active);
    });

    test('creates a new account for a different uid and phone', () {
      final existing = _account(
        id: 'a1',
        uid: 'u1',
        phone: '13800000000',
        token: 'old-token',
      );
      final candidate = _candidate(phone: '13900000000', mainToken: 'new-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: [existing],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(
              uid: 'u2',
              phone: '13900000000',
            ),
          ),
        ],
        currentId: 'a1',
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, hasLength(2));
      expect(resolved.accounts.last.token, 'new-token');
      expect(resolved.accounts.last.uid, 'u2');
      expect(resolved.currentId, 'a1');
    });

    test('collapses duplicate lines in one batch and lets the later token win', () {
      final first = _candidate(line: 1, mainToken: 'first-token');
      final second = _candidate(line: 2, mainToken: 'second-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([first, second]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: first,
            main: const TokenProbeResult.valid(uid: 'u1', phone: '13800000000'),
          ),
          ProbedToken(
            candidate: second,
            main: const TokenProbeResult.valid(uid: 'u1', phone: '13800000000'),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, hasLength(1));
      expect(resolved.accounts.single.token, 'second-token');
      expect(resolved.savedCount, 2);
    });

    test('skips an exact token that is already stored and adds a notice', () {
      final existing = _account(
        id: 'a1',
        uid: 'u1',
        token: 'existing-token',
      );
      final candidate = _candidate(mainToken: 'existing-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: [existing],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(uid: 'u1'),
          ),
        ],
        currentId: 'a1',
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.savedCount, 0);
      expect(resolved.accounts, hasLength(1));
      expect(resolved.notices.join(' '), contains('already'));
    });

    test('drops an invalid app token from a valid main-token line', () {
      final candidate = _candidate(
        mainToken: 'main-token',
        appToken: 'bad-app-token',
      );

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(uid: 'u1'),
            app: const TokenProbeResult.failure(
              TokenProbeFailure.rejected,
              message: 'bad app token',
            ),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, hasLength(1));
      expect(resolved.accounts.single.token, 'main-token');
      expect(resolved.accounts.single.appToken, isEmpty);
      expect(resolved.notices.join(' '), contains('app token'));
    });

    test('keeps an app token that belongs to the same uid', () {
      final candidate = _candidate(
        mainToken: 'main-token',
        appToken: 'app-token',
      );

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(
              uid: 'u1',
              phone: '13800000000',
            ),
            app: const TokenProbeResult.valid(
              uid: 'u1',
              phone: '13800000000',
            ),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts.single.appToken, 'app-token');
      expect(resolved.notices.join(' '), isNot(contains('another account')));
    });

    test('matches app token by phone when uid is absent', () {
      final candidate = _candidate(
        mainToken: 'main-token',
        appToken: 'app-token',
      );

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(phone: '138-0000-0000'),
            app: const TokenProbeResult.valid(phone: '13800000000'),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts.single.appToken, 'app-token');
    });

    test('drops an app token that resolves to another account', () {
      final candidate = _candidate(
        mainToken: 'main-token',
        appToken: 'other-app-token',
      );

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(uid: 'u1'),
            app: const TokenProbeResult.valid(uid: 'u2'),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts.single.appToken, isEmpty);
      expect(resolved.notices.join(' '), contains('another account'));
    });

    test('drops an app token when identity cannot be verified', () {
      final candidate = _candidate(
        mainToken: 'main-token',
        appToken: 'unverifiable-app-token',
      );

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(),
            app: const TokenProbeResult.valid(),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts.single.appToken, isEmpty);
      expect(resolved.notices.join(' '), contains('another account'));
    });

    test('excludes a line whose main probe is invalid and reports its message', () {
      final candidate = _candidate(mainToken: 'bad-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.failure(
              TokenProbeFailure.rejected,
              message: 'token rejected',
            ),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.accounts, isEmpty);
      expect(resolved.savedCount, 0);
      expect(resolved.errors.join(' '), contains('token rejected'));
      expect(resolved.errors.join(' '), contains('1'));
    });

    test('selects the first saved account when no current account exists', () {
      final candidate = _candidate(mainToken: 'new-token');

      final resolved = TokenImportResolver.resolve(
        parsed: _parsed([candidate]),
        existing: const [],
        probed: [
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(uid: 'u1'),
          ),
        ],
        currentId: null,
        now: DateTime.utc(2026, 2, 1),
      );

      expect(resolved.currentId, resolved.accounts.single.id);
    });
  });
}
