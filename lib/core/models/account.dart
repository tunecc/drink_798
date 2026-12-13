/// Local water account model.
///
/// The [id] is generated locally and never derived from the token or uid, so
/// an account keeps its identity while tokens are replaced.
enum AccountStatus { active, expired }

/// Which login channel a token belongs to.
///
/// `app` is the device channel stored in [Account.appToken]; `main` is the
/// points channel stored in [Account.token]. `unknown` means the probe could
/// not determine the channel and callers must fall back to the submitted slot.
enum TokenPlatform { unknown, app, main }

class Account {
  const Account({
    required this.id,
    this.uid = '',
    this.eid = '',
    this.phone = '',
    this.name = '',
    required this.token,
    this.appToken = '',
    this.status = AccountStatus.active,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String uid;
  final String eid;
  final String phone;
  final String name;
  final String token;
  final String appToken;
  final AccountStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isExpired => status == AccountStatus.expired;

  String get displayName {
    if (name.isNotEmpty) return name;
    if (phone.isNotEmpty) return phone;
    return id;
  }

  Account copyWith({
    String? uid,
    String? eid,
    String? phone,
    String? name,
    String? token,
    String? appToken,
    AccountStatus? status,
    DateTime? updatedAt,
  }) {
    return Account(
      id: id,
      uid: uid ?? this.uid,
      eid: eid ?? this.eid,
      phone: phone ?? this.phone,
      name: name ?? this.name,
      token: token ?? this.token,
      appToken: appToken ?? this.appToken,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'uid': uid,
      'eid': eid,
      'phone': phone,
      'name': name,
      'token': token,
      'appToken': appToken,
      'status': status.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final token = json['token'];
    final appToken = json['appToken'];
    final mainToken = token is String ? token : '';
    final deviceToken = appToken is String ? appToken : '';
    // Device-only accounts legitimately have an empty main token as long as
    // the app token is present.
    if (id is! String ||
        id.isEmpty ||
        (mainToken.isEmpty && deviceToken.isEmpty)) {
      throw const FormatException('Invalid account entry');
    }
    return Account(
      id: id,
      uid: _string(json['uid']),
      eid: _string(json['eid']),
      phone: _string(json['phone']),
      name: _string(json['name']),
      token: mainToken,
      appToken: deviceToken,
      status: json['status'] == 'expired'
          ? AccountStatus.expired
          : AccountStatus.active,
      createdAt: _date(json['createdAt']),
      updatedAt: _date(json['updatedAt']),
    );
  }

  static String _string(Object? value) => value is String ? value : '';

  static DateTime _date(Object? value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}

class TokenCandidate {
  const TokenCandidate({
    required this.lineNumber,
    required this.raw,
    required this.phone,
    required this.mainToken,
    required this.appToken,
  });

  final int lineNumber;
  final String raw;
  final String phone;
  final String mainToken;
  final String appToken;
}

class ImportLineError {
  const ImportLineError({
    required this.lineNumber,
    required this.raw,
    required this.message,
  });

  final int lineNumber;
  final String raw;
  final String message;
}

class ParsedTokenInput {
  const ParsedTokenInput({required this.candidates, required this.errors});

  final List<TokenCandidate> candidates;
  final List<ImportLineError> errors;
}

enum TokenProbeFailure { rejected, expired, rateLimited, unreachable }

class TokenProbeResult {
  const TokenProbeResult.valid({
    this.uid = '',
    this.eid = '',
    this.phone = '',
    this.name = '',
    this.platform = TokenPlatform.unknown,
  }) : valid = true,
       failure = null,
       message = null,
       code = null;

  const TokenProbeResult.failure(
    this.failure, {
    this.message,
    this.code,
  }) : valid = false,
       uid = '',
       eid = '',
       phone = '',
       name = '',
       platform = TokenPlatform.unknown;

  final bool valid;
  final String uid;
  final String eid;
  final String phone;
  final String name;
  final TokenPlatform platform;
  final TokenProbeFailure? failure;
  final String? message;
  final int? code;
}

class ProbedToken {
  const ProbedToken({
    required this.candidate,
    this.main,
    this.app,
  });

  final TokenCandidate candidate;
  final TokenProbeResult? main;
  final TokenProbeResult? app;
}

class ResolvedImport {
  const ResolvedImport({
    required this.accounts,
    required this.currentId,
    required this.savedCount,
    required this.errors,
    required this.notices,
  });

  final List<Account> accounts;
  final String? currentId;
  final int savedCount;
  final List<String> errors;
  final List<String> notices;

  bool get success => savedCount > 0;
}
