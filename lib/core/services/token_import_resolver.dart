import '../models/account.dart';
import 'account_store.dart';

enum _ImportSlot { main, app }

class _ImportToken {
  const _ImportToken({
    required this.token,
    required this.requestedSlot,
    required this.probe,
  });

  final String token;
  final _ImportSlot requestedSlot;
  final TokenProbeResult? probe;

  bool get valid => probe?.valid == true;

  TokenPlatform get platform => probe?.platform ?? TokenPlatform.unknown;

  /// Detected platform wins; an unknown platform falls back to the slot the
  /// user wrote the token in.
  _ImportSlot get slot {
    switch (platform) {
      case TokenPlatform.app:
        return _ImportSlot.app;
      case TokenPlatform.main:
        return _ImportSlot.main;
      case TokenPlatform.unknown:
        return requestedSlot;
    }
  }
}

enum _IdentityRelation { same, different, unknown }

/// Applies validated import candidates to the account list.
///
/// This layer is pure apart from ID generation: the caller supplies the
/// existing accounts, probe results, current account, and clock.
class TokenImportResolver {
  static ResolvedImport resolve({
    required ParsedTokenInput parsed,
    required List<Account> existing,
    required List<ProbedToken> probed,
    required String? currentId,
    required DateTime now,
  }) {
    final working = List<Account>.from(existing);
    final errors = <String>[];
    final notices = <String>[];
    var savedCount = 0;

    for (final result in probed) {
      final candidate = result.candidate;
      final line = candidate.lineNumber;

      final entries = <_ImportToken>[
        if (candidate.mainToken.isNotEmpty)
          _ImportToken(
            token: candidate.mainToken,
            requestedSlot: _ImportSlot.main,
            probe: result.main,
          ),
        if (candidate.appToken.isNotEmpty)
          _ImportToken(
            token: candidate.appToken,
            requestedSlot: _ImportSlot.app,
            probe: result.app,
          ),
      ];
      final validEntries = entries.where((entry) => entry.valid).toList();
      final invalidEntries = entries.where((entry) => !entry.valid).toList();

      if (validEntries.isEmpty) {
        final message = invalidEntries.isEmpty
            ? null
            : invalidEntries.first.probe?.message?.trim();
        errors.add(
          'Line $line: ${message == null || message.isEmpty ? 'Token 无效或已过期' : message}',
        );
        continue;
      }

      var kept = <_ImportToken>[...validEntries];
      var identityUnknown = false;
      if (validEntries.length >= 2) {
        final relation = _identityRelation(
          validEntries[0].probe!,
          validEntries[1].probe!,
        );
        if (relation == _IdentityRelation.different) {
          errors.add(
            'Line $line: 两个 Token 不属于同一账号，整行未保存',
          );
          continue;
        }
        if (relation == _IdentityRelation.unknown) {
          // Both tokens are valid but cannot be proven to share an identity.
          // Keep one rather than writing a potentially mixed account.
          final preferred = validEntries.firstWhere(
            (entry) => entry.platform == TokenPlatform.main,
            orElse: () => validEntries.first,
          );
          kept = [preferred];
          identityUnknown = true;
          notices.add(
            'Line $line: 无法确认两个 Token 属于同一账号，仅保存一个',
          );
        }
      }

      for (final entry in invalidEntries) {
        final label = entry.requestedSlot == _ImportSlot.app
            ? '设备 Token'
            : '主 Token';
        final reason = entry.probe?.failure == TokenProbeFailure.rateLimited
            ? '$label 未完成验证，已丢弃，仅保存另一个 Token'
            : '$label 无效，已丢弃，仅保存另一个 Token';
        notices.add('Line $line: $reason');
      }

      // A line cannot fill the same slot twice. Keep the entry that was both
      // written in, and detected for, this slot first.
      final bySlot = <_ImportSlot, _ImportToken>{};
      for (final entry in kept) {
        final current = bySlot[entry.slot];
        if (current == null) {
          bySlot[entry.slot] = entry;
          continue;
        }
        bySlot[entry.slot] = _prefer(entry, current);
        notices.add(
          'Line $line: 两个 Token 属于同一通道，仅保留一个',
        );
      }
      kept = bySlot.values.toList();

      final mainToken = bySlot[_ImportSlot.main]?.token ?? '';
      final appToken = bySlot[_ImportSlot.app]?.token ?? '';
      final corrected = kept.any(
        (entry) =>
            entry.platform != TokenPlatform.unknown &&
            entry.slot != entry.requestedSlot,
      );
      if (corrected) {
        notices.add(
          'Line $line: 已按平台自动调整 Token 位置',
        );
      }
      final unknownUsage = kept.any(
        (entry) => entry.platform == TokenPlatform.unknown,
      );
      if (unknownUsage && !identityUnknown) {
        notices.add(
          'Line $line: 无法确认 Token 用途，已按填写位置保存',
        );
      }

      var uid = '';
      var eid = '';
      var phone = candidate.phone;
      var name = '';
      for (final entry in kept) {
        final probe = entry.probe!;
        if (uid.isEmpty) uid = probe.uid.trim();
        if (eid.isEmpty) eid = probe.eid.trim();
        if (phone.isEmpty) phone = probe.phone.trim();
        if (name.isEmpty) name = probe.name.trim();
      }

      final holderIds = <String>{};
      for (final account in working) {
        for (final entry in kept) {
          if (account.token == entry.token || account.appToken == entry.token) {
            holderIds.add(account.id);
          }
        }
      }
      if (holderIds.length > 1) {
        errors.add(
          'Line $line: 两个 Token 已属于不同账号，整行未保存',
        );
        continue;
      }

      var index = -1;
      if (uid.isNotEmpty) {
        index = working.indexWhere((account) => account.uid == uid);
      }
      if (index < 0 && phone.isNotEmpty) {
        index = working.indexWhere((account) => account.phone == phone);
      }
      if (index < 0 && holderIds.length == 1) {
        index = working.indexWhere(
          (account) => account.id == holderIds.first,
        );
      }
      if (index >= 0 &&
          holderIds.isNotEmpty &&
          !holderIds.contains(working[index].id)) {
        errors.add(
          'Line $line: Token 已属于另一个账号，整行未保存',
        );
        continue;
      }

      if (index >= 0) {
        final current = working[index];
        final allTokensStored = kept.every((entry) {
          final target = entry.slot == _ImportSlot.main
              ? current.token
              : current.appToken;
          return target == entry.token;
        });
        if (allTokensStored) {
          notices.add('Line $line: Token 已存在，未重复保存');
          continue;
        }
        // Clearing a slot that already holds the token being moved prevents
        // the same token from ending up in both slots.
        final nextMain = mainToken.isNotEmpty
            ? mainToken
            : (appToken.isNotEmpty && current.token == appToken
                  ? ''
                  : current.token);
        final nextApp = appToken.isNotEmpty
            ? appToken
            : (mainToken.isNotEmpty && current.appToken == mainToken
                  ? ''
                  : current.appToken);
        working[index] = current.copyWith(
          uid: uid.isNotEmpty ? uid : current.uid,
          eid: eid.isNotEmpty ? eid : current.eid,
          phone: phone.isNotEmpty ? phone : current.phone,
          name: name.isNotEmpty ? name : current.name,
          token: nextMain,
          appToken: nextApp,
          status: AccountStatus.active,
          updatedAt: now,
        );
        notices.add('Line $line: 已合并到现有账号');
      } else {
        working.add(
          Account(
            id: AccountStore.newAccountId(),
            uid: uid,
            eid: eid,
            phone: phone,
            name: name,
            token: mainToken,
            appToken: appToken,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      savedCount++;
    }

    var nextCurrent = currentId;
    if (nextCurrent == null ||
        !working.any((account) => account.id == nextCurrent)) {
      nextCurrent = working.isEmpty ? null : working.first.id;
    }

    return ResolvedImport(
      accounts: working,
      currentId: nextCurrent,
      savedCount: savedCount,
      errors: errors,
      notices: notices,
    );
  }

  static _ImportToken _prefer(_ImportToken a, _ImportToken b) {
    final aKnown = a.platform != TokenPlatform.unknown;
    final bKnown = b.platform != TokenPlatform.unknown;
    if (aKnown != bKnown) return aKnown ? a : b;
    final aInPlace = a.requestedSlot == a.slot;
    final bInPlace = b.requestedSlot == b.slot;
    if (aInPlace != bInPlace) return aInPlace ? a : b;
    return a;
  }

  /// Whether two probes resolve to the same account. uid is authoritative when
  /// both sides provide it; otherwise a non-empty phone number decides.
  static _IdentityRelation _identityRelation(
    TokenProbeResult a,
    TokenProbeResult b,
  ) {
    if (a.uid.isNotEmpty && b.uid.isNotEmpty) {
      return a.uid == b.uid
          ? _IdentityRelation.same
          : _IdentityRelation.different;
    }
    final aPhone = _digits(a.phone);
    final bPhone = _digits(b.phone);
    if (aPhone.isNotEmpty && bPhone.isNotEmpty) {
      return aPhone == bPhone
          ? _IdentityRelation.same
          : _IdentityRelation.different;
    }
    return _IdentityRelation.unknown;
  }

  static String _digits(String value) =>
      value.replaceAll(RegExp(r'[^0-9]'), '');
}
