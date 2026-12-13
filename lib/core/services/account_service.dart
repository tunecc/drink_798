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

  /// 与账号服务共用同一个 API 实例，避免余额查询走另一份 Token 状态。
  DrinkApiService get apiService => _api;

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
    final notices = <String>[];

    final candidates = parsed.candidates;
    for (var index = 0; index < candidates.length; index++) {
      final candidate = candidates[index];
      final provided = <String>[
        candidate.mainToken,
        candidate.appToken,
      ].where((token) => token.isNotEmpty).toList();
      final holderIds = <String>{};
      var allStored = provided.isNotEmpty;
      for (final token in provided) {
        final holders = _store.accounts
            .where(
              (account) =>
                  account.token == token || account.appToken == token,
            )
            .map((account) => account.id);
        if (holders.isEmpty) {
          allStored = false;
          break;
        }
        holderIds.addAll(holders);
      }
      if (allStored && holderIds.length > 1) {
        errors.add(
          'Line ${candidate.lineNumber}: 两个 Token 已属于不同账号，整行未保存',
        );
        continue;
      }
      if (allStored) {
        // Nothing to probe and nothing to write; leave the stored slots alone.
        notices.add('Line ${candidate.lineNumber}: Token 已存在，未重复保存');
        continue;
      }

      final main = await _probeImportToken(candidate.mainToken);
      TokenProbeResult? app;
      if (candidate.appToken.isNotEmpty) {
        app = await _probeImportToken(candidate.appToken);
      }

      if (!main.valid && (app == null || !app.valid)) {
        final failure = !main.valid ? main : app!;
        final fallback = failure.failure == TokenProbeFailure.rateLimited
            ? '请求过于频繁'
            : 'Token 无效或已过期';
        final message = failure.message?.trim().isNotEmpty == true
            ? failure.message!.trim()
            : fallback;
        errors.add(
          candidate.appToken.isNotEmpty
              ? 'Line ${candidate.lineNumber}: 两个 Token 均无效（$message）'
              : 'Line ${candidate.lineNumber}: $message',
        );
        if (failure.failure == TokenProbeFailure.rateLimited) {
          _reportSkippedCandidates(candidates, index, errors);
          break;
        }
        continue;
      }

      probed.add(ProbedToken(candidate: candidate, main: main, app: app));
      if (main.failure == TokenProbeFailure.rateLimited ||
          app?.failure == TokenProbeFailure.rateLimited) {
        _reportSkippedCandidates(candidates, index, errors);
        break;
      }
    }

    if (probed.isEmpty) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: errors,
        notices: notices,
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
    notices.addAll(resolved.notices);

    if (resolved.savedCount == 0) {
      return AccountImportOutcome(
        savedCount: 0,
        errors: errors,
        notices: notices,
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
        notices: notices,
      );
    }

    _applyCurrent();
    _sessionEpoch++;
    return AccountImportOutcome(
      savedCount: resolved.savedCount,
      errors: errors,
      notices: notices,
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
  Future<bool> adoptActiveSession({
    String phone = '',
    TokenPlatform platform = TokenPlatform.unknown,
  }) async {
    // Read the SMS credentials before initialize(): initialize() applies the
    // stored current account over DrinkApiService and would otherwise replace
    // the session that was just created by SMS login.
    final token = _api.activeToken.trim();
    if (token.isEmpty) return false;
    final uid = _api.activeUid.trim();
    final eid = _api.activeEid.trim();
    final isApp =
        platform == TokenPlatform.app ||
        (platform == TokenPlatform.unknown && _api.activeTokenIsApp);

    await initialize();

    final normalizedPhone = phone.trim();
    final now = DateTime.now();

    Account? existing;
    existing = _firstWhere(
      (account) => account.token == token || account.appToken == token,
    );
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
        token: isApp ? '' : token,
        appToken: isApp ? token : '',
        status: AccountStatus.active,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      // A token detected as one platform must not stay in the other slot:
      // a device token previously stored in `token` (for example when the
      // platform probe failed during import) would otherwise be treated as a
      // points token by the score APIs.
      next = existing.copyWith(
        uid: uid.isNotEmpty ? uid : null,
        eid: eid.isNotEmpty ? eid : null,
        phone: normalizedPhone.isNotEmpty ? normalizedPhone : null,
        token: isApp ? (existing.token == token ? '' : null) : token,
        appToken: isApp ? token : (existing.appToken == token ? '' : null),
        status: AccountStatus.active,
        updatedAt: now,
      );
    }

    // `upsert` merges empty slots as "keep the stored token", which would undo
    // the duplicate-token cleanup above. Write the merged account through
    // `replaceAll` instead when the login updates an existing account.
    final persisted = existing == null
        ? await _store.upsert(next, makeCurrent: true)
        : await _store.replaceAll(
            [
              for (final account in _store.accounts)
                account.id == existing.id ? next : account,
            ],
            currentId: next.id,
          );
    if (!persisted) return false;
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

    final tokens = <String>[];
    if (account.token.trim().isNotEmpty) tokens.add(account.token);
    if (account.appToken.trim().isNotEmpty &&
        !tokens.contains(account.appToken)) {
      tokens.add(account.appToken);
    }
    if (tokens.isEmpty) {
      await _store.setStatus(id, AccountStatus.expired);
      return const AccountRecheckResult(
        valid: false,
        message: '账号没有可用的 Token',
      );
    }

    final probes = <TokenProbeResult>[];
    for (final token in tokens) {
      probes.add(await _probeImportToken(token));
    }
    final validProbes = probes.where((probe) => probe.valid).toList();
    final firstValid = validProbes.isEmpty ? null : validProbes.first;

    if (firstValid != null) {
      await _store.updateProfile(
        id,
        uid: firstValid.uid,
        eid: firstValid.eid,
        phone: firstValid.phone,
        name: firstValid.name,
      );
    }

    var mainToken = account.token;
    var appToken = account.appToken;
    final repaired = <String>[];
    final conflicts = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final probe = probes[i];
      if (!probe.valid) continue;
      final TokenPlatform platform = probe.platform;
      if (platform == TokenPlatform.unknown) continue;
      final targetIsApp = platform == TokenPlatform.app;
      if (targetIsApp ? appToken == token : mainToken == token) {
        // The token is already in its platform slot. Clear a duplicate left in
        // the other slot so the wrong channel cannot keep using it.
        if (targetIsApp && mainToken == token) {
          mainToken = '';
          repaired.add('App Token');
        } else if (!targetIsApp && appToken == token) {
          appToken = '';
          repaired.add('主 Token');
        }
        continue;
      }
      final targetOccupied = targetIsApp
          ? appToken.isNotEmpty && appToken != token
          : mainToken.isNotEmpty && mainToken != token;
      if (targetOccupied) {
        conflicts.add(targetIsApp ? 'App Token' : '主 Token');
        continue;
      }
      if (targetIsApp) {
        if (mainToken == token) mainToken = '';
        appToken = token;
      } else {
        if (appToken == token) appToken = '';
        mainToken = token;
      }
      repaired.add(targetIsApp ? 'App Token' : '主 Token');
    }
    if (mainToken != account.token || appToken != account.appToken) {
      await _store.updateTokens(id, token: mainToken, appToken: appToken);
    }

    final expiredFailures = probes.where(
      (probe) =>
          probe.failure == TokenProbeFailure.expired ||
          probe.failure == TokenProbeFailure.rejected,
    );
    final hasNetworkFailure = probes.any(
      (probe) =>
          !probe.valid &&
          probe.failure != TokenProbeFailure.expired &&
          probe.failure != TokenProbeFailure.rejected,
    );
    if (firstValid != null) {
      await _store.setStatus(id, AccountStatus.active);
      if (currentAccountId == id) _applyCurrent();
    } else if (expiredFailures.isNotEmpty) {
      await _store.setStatus(id, AccountStatus.expired);
    }

    final parts = <String>[];
    if (firstValid != null) {
      final validPlatforms = validProbes
          .map((probe) => probe.platform)
          .where((platform) => platform != TokenPlatform.unknown)
          .toSet();
      final hasMain = validPlatforms.contains(TokenPlatform.main);
      final hasApp = validPlatforms.contains(TokenPlatform.app);
      if (hasMain && hasApp) {
        parts.add('主 Token 与 App Token 均有效');
      } else if (hasApp) {
        parts.add('App Token 有效');
      } else if (hasMain) {
        parts.add('主 Token 有效');
      } else if (mainToken.isNotEmpty && appToken.isNotEmpty) {
        parts.add('主 Token 与 App Token 均有效');
      } else if (appToken.isNotEmpty) {
        parts.add('App Token 有效');
      } else {
        parts.add('Token 有效');
      }
      if (expiredFailures.isNotEmpty) {
        parts.add('另有 Token 无效或已过期');
      }
    } else if (expiredFailures.isNotEmpty) {
      final failure = expiredFailures.first;
      parts.add(
        failure.message?.trim().isNotEmpty == true
            ? failure.message!.trim()
            : 'Token 无效或已过期',
      );
    } else if (hasNetworkFailure) {
      final rateLimited = probes.any(
        (probe) => probe.failure == TokenProbeFailure.rateLimited,
      );
      parts.add(
        rateLimited ? '请求过于频繁，账号状态未改变' : '网络错误，账号状态未改变',
      );
    }
    if (repaired.isNotEmpty) {
      parts.add('已修正 Token 通道：${repaired.toSet().join('、')}');
    }
    if (conflicts.isNotEmpty) {
      parts.add('${conflicts.toSet().join('、')}槽位已被其他 Token 占用，未覆盖');
    }

    return AccountRecheckResult(
      valid: firstValid != null,
      message: parts.join('；'),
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
    if (current == null ||
        (current.token != token && current.appToken != token)) {
      return;
    }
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

  Future<TokenProbeResult> _probeImportToken(String token) async {
    final probe = await _api.probeToken(token);
    if (!probe.valid) return probe;
    final platform = await _api.detectTokenPlatform(token);
    if (platform == TokenPlatform.unknown) return probe;
    return TokenProbeResult.valid(
      uid: probe.uid,
      eid: probe.eid,
      phone: probe.phone,
      name: probe.name,
      platform: platform,
    );
  }

  void _applyCurrent() {
    final account = _store.currentAccount;
    if (account == null) {
      _api.clearCredentials();
      return;
    }
    // 设备操作优先使用主 token；只有设备登录的账号回退到 appToken。
    final useAppToken =
        account.token.isEmpty && account.appToken.isNotEmpty;
    _api.applyCredentials(
      uid: account.uid,
      eid: account.eid,
      token: useAppToken ? account.appToken : account.token,
      appToken: useAppToken,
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
