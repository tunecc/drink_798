import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import '../utils/account_prefs_keys.dart';

/// Persists the local account list as one versioned JSON document.
///
/// Mutations are serialized and committed to memory only after the write
/// succeeds, so a failed write leaves the previous snapshot usable.
class AccountStore {
  AccountStore({
    @visibleForTesting
    Future<bool> Function(String key, String value)? setStringOverride,
  }) : _setStringOverride = setStringOverride;

  static const String storeKey = 'drink_water_accounts_v1';
  static const String legacyTokenKey = 'drink_water_app_token';
  static const String legacyLoginKey = 'drink_water_app_is_login';

  static const int _version = 1;

  final Future<bool> Function(String key, String value)? _setStringOverride;

  List<Account> _accounts = const [];
  String? _currentAccountId;
  bool _loaded = false;
  int _writeCount = 0;
  Future<void> _writeTail = Future<void>.value();

  List<Account> get accounts => List<Account>.unmodifiable(_accounts);

  String? get currentAccountId => _currentAccountId;

  Account? get currentAccount {
    final id = _currentAccountId;
    if (id == null) return null;
    for (final account in _accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  bool get isLoaded => _loaded;

  int get writeCount => _writeCount;

  static String newAccountId() {
    final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final suffix = Random()
        .nextInt(36 * 36 * 36 * 36)
        .toRadixString(36)
        .padLeft(4, '0');
    return '$time$suffix';
  }

  Future<void> load() async {
    if (_loaded) return;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storeKey);

    if (raw != null) {
      final parsed = _parse(raw);
      if (parsed == null) {
        // A corrupt document must not block login or throw on every request.
        _accounts = const [];
        _currentAccountId = null;
        _loaded = true;
        return;
      }
      _accounts = parsed.accounts;
      _currentAccountId = parsed.currentId;
      _loaded = true;
      await _mirrorCurrent(prefs);
      return;
    }

    await _migrateLegacy(prefs);
    _loaded = true;
  }

  Future<bool> replaceAll(
    List<Account> accounts, {
    required String? currentId,
  }) {
    return _enqueue(() async {
      final next = List<Account>.from(accounts);
      final nextCurrent = _validCurrentId(next, currentId);
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, nextCurrent)) return false;
      _accounts = next;
      _currentAccountId = nextCurrent;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<bool> upsert(Account account, {bool makeCurrent = false}) {
    return _enqueue(() async {
      final next = List<Account>.from(_accounts);
      final index = _indexOfIdentity(next, account);
      final Account merged;
      if (index >= 0) {
        merged = _merge(next[index], account);
        next[index] = merged;
      } else {
        merged = account;
        next.add(merged);
      }

      final nextCurrent = makeCurrent ? merged.id : _currentAccountId;
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, nextCurrent)) return false;
      _accounts = next;
      _currentAccountId = nextCurrent;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<bool> delete(String id) {
    return _enqueue(() async {
      final next =
          _accounts.where((account) => account.id != id).toList(growable: false);
      var nextCurrent = _currentAccountId == id ? null : _currentAccountId;
      if (nextCurrent != null &&
          !next.any((account) => account.id == nextCurrent)) {
        nextCurrent = null;
      }
      nextCurrent ??= next.isEmpty ? null : next.first.id;

      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, nextCurrent)) return false;
      _accounts = next;
      _currentAccountId = nextCurrent;
      await _removeAccountPreferences(prefs, id);
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  /// Removes only the deleted account's scoped keys; other accounts keep theirs.
  Future<void> _removeAccountPreferences(
    SharedPreferences prefs,
    String id,
  ) async {
    final prefix = 'account:$id:';
    final keys = prefs
        .getKeys()
        .where((key) => key.startsWith(prefix))
        .toList(growable: false);
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  Future<bool> setCurrent(String id) {
    return _enqueue(() async {
      if (!_accounts.any((account) => account.id == id)) return false;
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(_accounts, id)) return false;
      _currentAccountId = id;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  /// Keeps the stored accounts but leaves no account selected.
  Future<bool> clearCurrent() {
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(_accounts, null)) return false;
      _currentAccountId = null;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<bool> setStatus(String id, AccountStatus status) {
    return _enqueue(() async {
      final index = _accounts.indexWhere((account) => account.id == id);
      if (index < 0) return false;
      final next = List<Account>.from(_accounts);
      next[index] = next[index].copyWith(
        status: status,
        updatedAt: DateTime.now(),
      );
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, _currentAccountId)) return false;
      _accounts = next;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<bool> updateTokens(
    String id, {
    String? token,
    String? appToken,
  }) {
    return _enqueue(() async {
      final index = _accounts.indexWhere((account) => account.id == id);
      if (index < 0) return false;
      final current = _accounts[index];
      final next = List<Account>.from(_accounts);
      next[index] = current.copyWith(
        // Empty strings clear a slot; null keeps the existing value.
        token: token,
        appToken: appToken,
        updatedAt: DateTime.now(),
      );
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, _currentAccountId)) return false;
      _accounts = next;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<bool> updateProfile(
    String id, {
    String? uid,
    String? eid,
    String? phone,
    String? name,
  }) {
    return _enqueue(() async {
      final index = _accounts.indexWhere((account) => account.id == id);
      if (index < 0) return false;
      final current = _accounts[index];
      final next = List<Account>.from(_accounts);
      next[index] = current.copyWith(
        uid: _nonEmpty(uid) ?? current.uid,
        eid: _nonEmpty(eid) ?? current.eid,
        phone: _nonEmpty(phone) ?? current.phone,
        name: _nonEmpty(name) ?? current.name,
        updatedAt: DateTime.now(),
      );
      final prefs = await SharedPreferences.getInstance();
      if (!await _persist(next, _currentAccountId)) return false;
      _accounts = next;
      await _mirrorCurrent(prefs);
      return true;
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _writeTail = _writeTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<bool> _persist(List<Account> accounts, String? currentId) async {
    _writeCount++;
    final raw = jsonEncode({
      'version': _version,
      'currentAccountId': currentId,
      'accounts': accounts.map((account) => account.toJson()).toList(),
    });
    final override = _setStringOverride;
    if (override != null) return override(storeKey, raw);
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(storeKey, raw);
  }

  Future<void> _migrateLegacy(SharedPreferences prefs) async {
    final raw = prefs.getString(legacyTokenKey);
    if (raw == null) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final token = decoded['token'];
      if (token is! String || token.trim().isEmpty) return;

      final now = DateTime.now();
      final isApp = decoded['isApp'] == true;
      final account = Account(
        id: newAccountId(),
        uid: _string(decoded['uid']),
        eid: _string(decoded['eid']),
        token: isApp ? '' : token,
        appToken: isApp ? token : '',
        createdAt: now,
        updatedAt: now,
      );
      _accounts = [account];
      _currentAccountId = account.id;

      if (await _persist(_accounts, _currentAccountId)) {
        await _copyLegacyDevicePreferences(prefs, account.id);
        await _mirrorCurrent(prefs);
      }
    } catch (_) {
      // A broken legacy value is treated as no token; the user can log in.
      _accounts = const [];
      _currentAccountId = null;
    }
  }

  Future<void> _copyLegacyDevicePreferences(
    SharedPreferences prefs,
    String accountId,
  ) async {
    final keys = AccountPrefsKeys(accountId);
    const names = [
      'last_selected_device_id',
      'default_device_id',
      'device_order',
      'device_list_layout',
    ];

    for (final name in names) {
      if (name == 'device_order') {
        try {
          final list = prefs.getStringList(name);
          if (list != null) {
            await prefs.setStringList(keys.key(name), list);
          }
        } catch (_) {
          // Wrong stored type; leave the scoped value absent.
        }
        continue;
      }

      try {
        final value = prefs.getString(name);
        if (value != null) {
          await prefs.setString(keys.key(name), value);
        }
      } catch (_) {
        // Wrong stored type; leave the scoped value absent.
      }
    }

    for (final key in prefs.getKeys()) {
      if (!key.startsWith('device_note_')) continue;
      // get() instead of getString(): a wrong stored type must not throw and
      // send the whole migration into its catch, which would drop the accounts
      // already written to the store for the rest of this launch.
      final value = prefs.get(key);
      if (value is String) {
        await prefs.setString(keys.key(key), value);
      }
    }
  }

  Future<void> _mirrorCurrent(SharedPreferences prefs) async {
    final current = currentAccount;
    if (current == null) {
      await prefs.setBool(legacyLoginKey, false);
      await prefs.remove(legacyTokenKey);
      return;
    }
    final useApp = current.token.isEmpty && current.appToken.isNotEmpty;
    await prefs.setString(
      legacyTokenKey,
      jsonEncode({
        'uid': current.uid,
        'eid': current.eid,
        'token': useApp ? current.appToken : current.token,
        'isApp': useApp,
      }),
    );
    await prefs.setBool(legacyLoginKey, true);
  }

  String? _validCurrentId(List<Account> accounts, String? currentId) {
    if (currentId != null &&
        accounts.any((account) => account.id == currentId)) {
      return currentId;
    }
    return accounts.isEmpty ? null : accounts.first.id;
  }

  int _indexOfIdentity(List<Account> accounts, Account incoming) {
    final byId = accounts.indexWhere((account) => account.id == incoming.id);
    if (byId >= 0) return byId;

    if (incoming.uid.isNotEmpty) {
      final byUid =
          accounts.indexWhere((account) => account.uid == incoming.uid);
      if (byUid >= 0) return byUid;
    }

    if (incoming.phone.isNotEmpty) {
      final byPhone =
          accounts.indexWhere((account) => account.phone == incoming.phone);
      if (byPhone >= 0) return byPhone;
    }

    return -1;
  }

  Account _merge(Account existing, Account incoming) {
    return existing.copyWith(
      uid: incoming.uid.isNotEmpty ? incoming.uid : existing.uid,
      eid: incoming.eid.isNotEmpty ? incoming.eid : existing.eid,
      phone: incoming.phone.isNotEmpty ? incoming.phone : existing.phone,
      name: incoming.name.isNotEmpty ? incoming.name : existing.name,
      token: incoming.token.isNotEmpty ? incoming.token : existing.token,
      appToken:
          incoming.appToken.isNotEmpty ? incoming.appToken : existing.appToken,
      status: incoming.status,
      updatedAt: incoming.updatedAt,
    );
  }

  _ParsedStore? _parse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final accountsRaw = decoded['accounts'];
      if (accountsRaw is! List) return null;

      final accounts = <Account>[];
      for (final entry in accountsRaw) {
        if (entry is! Map) return null;
        accounts.add(Account.fromJson(Map<String, dynamic>.from(entry)));
      }

      final currentRaw = decoded['currentAccountId'];
      final currentId = currentRaw is String ? currentRaw : null;
      return _ParsedStore(
        accounts: accounts,
        currentId: _validCurrentId(accounts, currentId),
      );
    } catch (_) {
      return null;
    }
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class _ParsedStore {
  const _ParsedStore({required this.accounts, required this.currentId});

  final List<Account> accounts;
  final String? currentId;
}
