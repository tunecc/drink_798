/// Local water account model.
///
/// The [id] is generated locally and never derived from the token or uid, so
/// an account keeps its identity while tokens are replaced.
enum AccountStatus { active, expired }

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
    if (id is! String || id.isEmpty || token is! String || token.isEmpty) {
      throw const FormatException('Invalid account entry');
    }
    return Account(
      id: id,
      uid: _string(json['uid']),
      eid: _string(json['eid']),
      phone: _string(json['phone']),
      name: _string(json['name']),
      token: token,
      appToken: _string(json['appToken']),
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
       name = '';

  final bool valid;
  final String uid;
  final String eid;
  final String phone;
  final String name;
  final TokenProbeFailure? failure;
  final String? message;
  final int? code;
}

class ProbedToken {
  const ProbedToken({
    required this.candidate,
    required this.main,
    this.app,
  });

  final TokenCandidate candidate;
  final TokenProbeResult main;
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
