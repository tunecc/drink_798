import '../models/account.dart';
import 'account_store.dart';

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

      if (!result.main.valid) {
        final message = result.main.message?.trim();
        errors.add(
          'Line $line: ${message == null || message.isEmpty ? 'Token 无效或已过期' : message}',
        );
        continue;
      }

      final mainToken = candidate.mainToken;
      final appToken = candidate.appToken;
      final duplicate = working.any(
        (account) =>
            account.token == mainToken ||
            (appToken.isNotEmpty &&
                (account.appToken == appToken || account.token == appToken)),
      );
      if (duplicate) {
        notices.add('Line $line: token already stored');
        continue;
      }

      final uid = result.main.uid.trim();
      final phone = result.main.phone.trim().isNotEmpty
          ? result.main.phone.trim()
          : candidate.phone;
      final appValid =
          appToken.isNotEmpty && result.app != null && result.app!.valid;
      // A device-capable app token is only usable for the same account. Keep
      // it only when both probes agree on uid (or on phone when uid is absent).
      final appSameIdentity = appValid && _sameIdentity(result.main, result.app!);

      if (appToken.isNotEmpty && !appValid) {
        final reason = result.app?.failure == TokenProbeFailure.rateLimited
            ? 'app token not verified; only the main token was saved'
            : 'app token rejected; only the main token was saved';
        notices.add('Line $line: $reason');
      } else if (appToken.isNotEmpty && appValid && !appSameIdentity) {
        notices.add(
          'Line $line: app token belongs to another account; '
          'only the main token was saved',
        );
      }

      var index = -1;
      if (uid.isNotEmpty) {
        index = working.indexWhere((account) => account.uid == uid);
      }
      if (index < 0 && phone.isNotEmpty) {
        index = working.indexWhere((account) => account.phone == phone);
      }

      if (index >= 0) {
        final current = working[index];
        working[index] = current.copyWith(
          uid: uid.isNotEmpty ? uid : current.uid,
          eid: result.main.eid.trim().isNotEmpty
              ? result.main.eid.trim()
              : current.eid,
          phone: phone.isNotEmpty ? phone : current.phone,
          name: result.main.name.trim().isNotEmpty
              ? result.main.name.trim()
              : current.name,
          token: mainToken,
          appToken: appSameIdentity ? appToken : current.appToken,
          status: AccountStatus.active,
          updatedAt: now,
        );
        notices.add('Line $line: merged into existing account');
      } else {
        working.add(
          Account(
            id: AccountStore.newAccountId(),
            uid: uid,
            eid: result.main.eid.trim(),
            phone: phone,
            name: result.main.name.trim(),
            token: mainToken,
            appToken: appSameIdentity ? appToken : '',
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

  /// Whether two probes resolve to the same account. uid is authoritative when
  /// both sides provide it; otherwise a non-empty phone number is required.
  static bool _sameIdentity(TokenProbeResult main, TokenProbeResult app) {
    if (main.uid.isNotEmpty && app.uid.isNotEmpty) {
      return main.uid == app.uid;
    }
    final mainPhone = _digits(main.phone);
    final appPhone = _digits(app.phone);
    if (mainPhone.isNotEmpty && appPhone.isNotEmpty) {
      return mainPhone == appPhone;
    }
    return false;
  }

  static String _digits(String value) =>
      value.replaceAll(RegExp(r'[^0-9]'), '');
}
