import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import 'account_store.dart';
import 'drink_api_service.dart';
import 'token_import_parser.dart';
import 'token_import_resolver.dart';

class AccountImportOutcome {
  const AccountImportOutcome({
    required this.savedCount,
    required this.errors,
    required this.notices,
  });

  final int savedCount;
  final List<String> errors;
  final List<String> notices;

  bool get success => savedCount > 0;

  /// True when every submitted line was already stored: nothing was written,
  /// but the input was not invalid either.
  bool get duplicateOnly =>
      savedCount == 0 && errors.isEmpty && notices.isNotEmpty;
}

class AccountRecheckResult {
  const AccountRecheckResult({required this.valid, required this.message});

  final bool valid;
  final String message;
}

/// Orchestrates account persistence, token probing, switching, and expiry.
class AccountService {
  AccountService({AccountStore? store, DrinkApiService? apiService})
    : _store = store ?? AccountStore(),
      _api = apiService ?? DrinkApiService();

  static const String riskNoticeKey = 'account_risk_notice_shown';

  static AccountService get to => Get.find<AccountService>();

  final AccountStore _store;
  final DrinkApiService _api;

  bool _initialized = false;
  int _sessionEpoch = 0;

  List<Account> get accounts => _store.accounts;

  Account? get current => _store.currentAccount;

  String? get currentAccountId => _store.currentAccountId;

  int get sessionEpoch => _sessionEpoch;

  Future<void> initialize() async {
    if (_initialized) return;
    await _store.load();
    _api.onSessionExpired = markExpiredIfCurrent;
    _applyCurrent();
    _initialized = true;
  }

  Future<AccountImportOutcome> importInput(String raw) async {
    await initialize();

    final parsed = TokenImportParser.parse(raw);
    final errors = parsed.errors.map(_formatLineError).toList();
    if (parsed.candidates.isEmpty) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: errors,
        notices: const [],
      );
    }

    final probed = <ProbedToken>[];
    var rateLimited = false;

    final candidates = parsed.candidates;
    for (var index = 0; index < candidates.length; index++) {
      final candidate = candidates[index];
      if (_store.accounts.any(
        (account) =>
            account.token == candidate.mainToken ||
            (candidate.appToken.isNotEmpty &&
                account.appToken == candidate.appToken),
      )) {
        // Resolver reports the duplicate without another network call.
        probed.add(
          ProbedToken(
            candidate: candidate,
            main: const TokenProbeResult.valid(),
          ),
        );
        continue;
      }

      final main = await _api.probeToken(candidate.mainToken);
      if (!main.valid) {
        final fallback = main.failure == TokenProbeFailure.rateLimited
            ? '请求过于频繁'
            : 'Token 无效或已过期';
        errors.add(
          'Line ${candidate.lineNumber}: '
          '${main.message?.trim().isNotEmpty == true ? main.message!.trim() : fallback}',
        );
        if (main.failure == TokenProbeFailure.rateLimited) {
          rateLimited = true;
          _reportSkippedCandidates(candidates, index, errors);
          break;
        }
        continue;
      }

      TokenProbeResult? app;
      if (candidate.appToken.isNotEmpty) {
        app = await _api.probeToken(candidate.appToken);
        if (app.failure == TokenProbeFailure.rateLimited) {
          rateLimited = true;
        }
      }

      probed.add(ProbedToken(candidate: candidate, main: main, app: app));
      if (rateLimited) {
        _reportSkippedCandidates(candidates, index, errors);
        break;
      }
    }

    if (probed.isEmpty) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: errors,
        notices: const [],
      );
    }

    final resolved = TokenImportResolver.resolve(
      parsed: parsed,
      existing: _store.accounts,
      probed: probed,
      currentId: _store.currentAccountId,
      now: DateTime.now(),
    );
    errors.addAll(resolved.errors);

    if (resolved.savedCount == 0) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: errors,
        notices: resolved.notices,
      );
    }

    final persisted = await _store.replaceAll(
      resolved.accounts,
      currentId: resolved.currentId,
    );
    if (!persisted) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: [...errors, '保存账号失败，请重试'],
        notices: resolved.notices,
      );
    }

    _applyCurrent();
    _sessionEpoch++;
    return AccountImportOutcome(
      savedCount: resolved.savedCount,
      errors: errors,
      notices: resolved.notices,
    );
  }

  Future<bool> switchTo(String id) async {
    await initialize();
    if (currentAccountId == id) return true;
    if (!await _store.setCurrent(id)) return false;
    _applyCurrent();
    _sessionEpoch++;
    return true;
  }

  /// Leaves the account list intact but clears the active session.
  Future<void> clearCurrent() async {
    await initialize();
    if (currentAccountId == null) return;
    await _store.clearCurrent();
    _applyCurrent();
    _sessionEpoch++;
  }

  /// Adopts the credentials an SMS login just stored in [DrinkApiService].
  ///
  /// Without this, the next startup mirrors the store's current account over
  /// the legacy token written by SMS login and silently signs the user back
  /// into the previous account.
  Future<bool> adoptActiveSession({String phone = ''}) async {
    // Read the SMS credentials before initialize(): initialize() applies the
    // stored current account over DrinkApiService and would otherwise replace
    // the session that was just created by SMS login.
    final token = _api.activeToken.trim();
    if (token.isEmpty) return false;
    final uid = _api.activeUid.trim();
    final eid = _api.activeEid.trim();

    await initialize();

    final normalizedPhone = phone.trim();
    final now = DateTime.now();

    Account? existing;
    existing = _firstWhere((account) => account.token == token);
    if (existing == null && uid.isNotEmpty) {
      existing = _firstWhere((account) => account.uid == uid);
    }
    if (existing == null && normalizedPhone.isNotEmpty) {
      existing = _firstWhere(
        (account) => account.phone == normalizedPhone,
      );
    }

    final Account next;
    if (existing == null) {
      next = Account(
        id: AccountStore.newAccountId(),
        uid: uid,
        eid: eid,
        phone: normalizedPhone,
        name: '',
        token: token,
        status: AccountStatus.active,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      next = existing.copyWith(
        uid: uid.isNotEmpty ? uid : null,
        eid: eid.isNotEmpty ? eid : null,
        phone: normalizedPhone.isNotEmpty ? normalizedPhone : null,
        token: token,
        status: AccountStatus.active,
        updatedAt: now,
      );
    }

    if (!await _store.upsert(next, makeCurrent: true)) return false;
    _applyCurrent();
    _sessionEpoch++;
    return true;
  }

  Future<AccountRecheckResult> recheck(String id) async {
    await initialize();
    final account = _find(id);
    if (account == null) {
      return const AccountRecheckResult(
        valid: false,
        message: '账号不存在',
      );
    }

    final probe = await _api.probeToken(account.token);
    if (probe.valid) {
      await _store.updateProfile(
        id,
        uid: probe.uid,
        eid: probe.eid,
        phone: probe.phone,
        name: probe.name,
      );
      await _store.setStatus(id, AccountStatus.active);
      if (currentAccountId == id) _applyCurrent();
      return const AccountRecheckResult(valid: true, message: 'Token 有效');
    }

    if (probe.failure == TokenProbeFailure.expired ||
        probe.failure == TokenProbeFailure.rejected) {
      await _store.setStatus(id, AccountStatus.expired);
      return AccountRecheckResult(
        valid: false,
        message: probe.message?.trim().isNotEmpty == true
            ? probe.message!.trim()
            : 'Token 无效或已过期',
      );
    }

    return AccountRecheckResult(
      valid: false,
      message: probe.failure == TokenProbeFailure.rateLimited
          ? '请求过于频繁，账号状态未改变'
          : '网络错误，账号状态未改变',
    );
  }

  Future<bool> rename(String id, String name) async {
    await initialize();
    return _store.updateProfile(id, name: name.trim());
  }

  Future<bool> delete(String id) async {
    await initialize();
    final wasCurrent = currentAccountId == id;
    if (!await _store.delete(id)) return false;
    if (wasCurrent) {
      _applyCurrent();
      _sessionEpoch++;
    }
    return true;
  }

  Future<void> markExpiredIfCurrent(String token) async {
    final current = _store.currentAccount;
    if (current == null || current.token != token) return;
    if (current.status == AccountStatus.expired) return;
    await _store.setStatus(current.id, AccountStatus.expired);
  }

  Future<bool> isRiskNoticeAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(riskNoticeKey) ?? false;
  }

  Future<void> acceptRiskNotice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(riskNoticeKey, true);
  }

  void _applyCurrent() {
    final account = _store.currentAccount;
    if (account == null) {
      _api.clearCredentials();
      return;
    }
    _api.applyCredentials(
      uid: account.uid,
      eid: account.eid,
      token: account.token,
    );
  }

  Account? _find(String id) {
    for (final account in _store.accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  Account? _firstWhere(bool Function(Account account) test) {
    for (final account in _store.accounts) {
      if (test(account)) return account;
    }
    return null;
  }

  void _reportSkippedCandidates(
    List<TokenCandidate> candidates,
    int processedIndex,
    List<String> errors,
  ) {
    for (var index = processedIndex + 1; index < candidates.length; index++) {
      errors.add(
        'Line ${candidates[index].lineNumber}: 请求过于频繁，本行未处理',
      );
    }
  }

  String _formatLineError(ImportLineError error) {
    if (error.lineNumber > 0) {
      return 'Line ${error.lineNumber}: ${error.message}';
    }
    return error.message;
  }
}
