import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One credential attempt inside a device-operation failure.
class DiagnosticAttempt {
  const DiagnosticAttempt({
    required this.credential,
    required this.tokenFingerprint,
    this.httpStatus,
    this.code,
    this.message,
    this.transportError,
  });

  /// `main` or `app`.
  final String credential;

  /// Masked fingerprint produced by `tokenFingerprint`; never a full token.
  final String tokenFingerprint;
  final int? httpStatus;
  final int? code;
  final String? message;
  final String? transportError;

  Map<String, dynamic> toJson() => {
    'credential': credential,
    'token': tokenFingerprint,
    'httpStatus': httpStatus,
    'code': code,
    'message': message,
    'transportError': transportError,
  };

  factory DiagnosticAttempt.fromJson(Map<String, dynamic> json) {
    return DiagnosticAttempt(
      credential: DeviceFailureDiagnostic._string(json['credential'], 'main'),
      tokenFingerprint: DeviceFailureDiagnostic._string(json['token'], 'empty'),
      httpStatus: DeviceFailureDiagnostic._int(json['httpStatus']),
      code: DeviceFailureDiagnostic._int(json['code']),
      message: DeviceFailureDiagnostic._nullableString(json['message']),
      transportError: DeviceFailureDiagnostic._nullableString(
        json['transportError'],
      ),
    );
  }

  String describe() {
    final label = credential == 'app' ? '应用 Token' : '主 Token';
    final parts = <String>['$label ($tokenFingerprint)'];
    if (httpStatus != null) parts.add('HTTP $httpStatus');
    if (code != null) parts.add('业务码 $code');
    if (transportError != null && transportError!.isNotEmpty) {
      parts.add('网络错误 $transportError');
    }
    if (message != null && message!.isNotEmpty) {
      parts.add('服务端信息 $message');
    }
    return parts.join(' · ');
  }
}

/// One recorded device-operation failure.
///
/// Every identifier is already masked before the entry is created, so the
/// persisted JSON and the copied text cannot contain a full token.
class DeviceFailureDiagnostic {
  const DeviceFailureDiagnostic({
    required this.time,
    required this.operation,
    required this.endpoint,
    required this.accountUidMasked,
    required this.accountEidMasked,
    required this.accountPhoneMasked,
    required this.deviceIdMasked,
    required this.appVersion,
    required this.platform,
    required this.appTokenState,
    required this.appTokenIdentity,
    required this.fallbackOutcome,
    required this.attempts,
  });

  final DateTime time;

  /// `start` or `stop`.
  final String operation;
  final String endpoint;
  final String accountUidMasked;
  final String accountEidMasked;
  final String accountPhoneMasked;
  final String deviceIdMasked;
  final String appVersion;
  final String platform;

  /// `present` or `absent`.
  final String appTokenState;

  /// `not-checked`, `matched`, `mismatched`, `unverifiable` or `invalid`.
  final String appTokenIdentity;

  /// `not-attempted`, `succeeded` or `failed`.
  final String fallbackOutcome;
  final List<DiagnosticAttempt> attempts;

  Map<String, dynamic> toJson() => {
    'time': time.toIso8601String(),
    'operation': operation,
    'endpoint': endpoint,
    'accountUid': accountUidMasked,
    'accountEid': accountEidMasked,
    'accountPhone': accountPhoneMasked,
    'deviceId': deviceIdMasked,
    'appVersion': appVersion,
    'platform': platform,
    'appTokenState': appTokenState,
    'appTokenIdentity': appTokenIdentity,
    'fallbackOutcome': fallbackOutcome,
    'attempts': attempts.map((attempt) => attempt.toJson()).toList(),
  };

  factory DeviceFailureDiagnostic.fromJson(Map<String, dynamic> json) {
    final rawAttempts = json['attempts'];
    final attempts = rawAttempts is List
        ? rawAttempts
              .whereType<Map>()
              .map(
                (entry) => DiagnosticAttempt.fromJson(
                  Map<String, dynamic>.from(entry),
                ),
              )
              .toList()
        : const <DiagnosticAttempt>[];
    return DeviceFailureDiagnostic(
      time: _date(json['time']),
      operation: _string(json['operation'], 'start'),
      endpoint: _string(json['endpoint'], '-'),
      accountUidMasked: _string(json['accountUid'], '-'),
      accountEidMasked: _string(json['accountEid'], '-'),
      accountPhoneMasked: _string(json['accountPhone'], '-'),
      deviceIdMasked: _string(json['deviceId'], '-'),
      appVersion: _string(json['appVersion'], '-'),
      platform: _string(json['platform'], '-'),
      appTokenState: _string(json['appTokenState'], 'absent'),
      appTokenIdentity: _string(json['appTokenIdentity'], 'not-checked'),
      fallbackOutcome: _string(json['fallbackOutcome'], 'not-attempted'),
      attempts: attempts,
    );
  }

  /// Stable, human-readable, copy-friendly diagnostic text.
  String toText() {
    final buffer = StringBuffer()
      ..writeln('drink_798 诊断信息 v1')
      ..writeln('时间: ${_formatTime(time)}')
      ..writeln('操作: $operation ($endpoint)')
      ..writeln('App: $appVersion · $platform')
      ..writeln(
        '账号: uid=$accountUidMasked eid=$accountEidMasked '
        'phone=$accountPhoneMasked',
      )
      ..writeln('设备: $deviceIdMasked')
      ..writeln('应用 Token: $appTokenState · identity=$appTokenIdentity')
      ..writeln('回退: $fallbackOutcome');
    for (var index = 0; index < attempts.length; index++) {
      buffer.writeln('尝试 ${index + 1}: ${attempts[index].describe()}');
    }
    return buffer.toString().trimRight();
  }

  static String _formatTime(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  static String _string(Object? value, String fallback) {
    if (value is String && value.isNotEmpty) return value;
    return fallback;
  }

  static String? _nullableString(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  static DateTime _date(Object? value) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}

/// Persists the most recent device-operation failures for user-initiated
/// diagnostic copying. Successful operations never write here, so they cannot
/// push out the failures a user is reporting.
class DiagnosticLog {
  DiagnosticLog({this.capacity = 5});

  static const String storageKey = 'drink_water_diagnostics_v1';

  final int capacity;
  Future<void> _chain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _chain = _chain.catchError((_) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> record(DeviceFailureDiagnostic entry) {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      final entries = _decode(prefs.getString(storageKey));
      final next = [entry, ...entries].take(capacity).toList();
      await prefs.setString(
        storageKey,
        jsonEncode(next.map((item) => item.toJson()).toList()),
      );
    });
  }

  Future<List<DeviceFailureDiagnostic>> readRecent() {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      return _decode(prefs.getString(storageKey));
    });
  }

  Future<void> clear() {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, '[]');
    });
  }

  List<DeviceFailureDiagnostic> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return const [];
      final entries = <DeviceFailureDiagnostic>[];
      for (final item in data) {
        if (item is! Map) continue;
        try {
          entries.add(
            DeviceFailureDiagnostic.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {
          // Skip one bad entry instead of discarding the whole history.
        }
      }
      return entries;
    } catch (_) {
      return const [];
    }
  }
}

/// Joins several diagnostics into one copyable block, newest first.
String diagnosticsCopyText(List<DeviceFailureDiagnostic> entries) {
  if (entries.isEmpty) return '';
  return entries.map((entry) => entry.toText()).join('\n\n---\n\n');
}
