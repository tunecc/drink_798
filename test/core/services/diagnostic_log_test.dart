import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/services/diagnostic_log.dart';

DeviceFailureDiagnostic _entry({
  required int seconds,
  String operation = 'start',
}) {
  return DeviceFailureDiagnostic(
    time: DateTime(2026, 12, 13, 10, 0, seconds),
    operation: operation,
    endpoint: '/dev/start',
    accountUidMasked: '****1234',
    accountEidMasked: '****',
    accountPhoneMasked: '****5678',
    deviceIdMasked: '****9012',
    appVersion: '1.2.0+11',
    platform: 'android',
    appTokenState: 'present',
    appTokenIdentity: 'matched',
    fallbackOutcome: 'failed',
    attempts: [
      const DiagnosticAttempt(
        credential: 'main',
        tokenFingerprint: 'len=32 abcd****wxyz',
        httpStatus: 200,
        code: -21,
        message: '扫码或应用市场下载慧生活798APP',
      ),
      const DiagnosticAttempt(
        credential: 'app',
        tokenFingerprint: 'len=32 efgh****uvwx',
        httpStatus: 200,
        code: -21,
        message: '扫码或应用市场下载慧生活798APP',
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('DeviceFailureDiagnostic', () {
    test('toText contains the diagnostic fields and no complete token', () {
      final text = _entry(seconds: 1).toText();

      expect(text, contains('drink_798 诊断信息 v1'));
      expect(text, contains('操作: start (/dev/start)'));
      expect(text, contains('App: 1.2.0+11 · android'));
      expect(text, contains('uid=****1234'));
      expect(text, contains('设备: ****9012'));
      expect(text, contains('HTTP 200'));
      expect(text, contains('业务码 -21'));
      expect(text, contains('扫码或应用市场下载慧生活798APP'));
      expect(text, contains('len=32 abcd****wxyz'));
      expect(text, isNot(contains('abcdefghijklmnopqrstuvwxyz')));
    });

    test('round trips through JSON without losing the masked fields', () {
      final original = _entry(seconds: 2);
      final restored = DeviceFailureDiagnostic.fromJson(original.toJson());

      expect(restored.time, original.time);
      expect(restored.operation, original.operation);
      expect(restored.appTokenIdentity, 'matched');
      expect(restored.attempts, hasLength(2));
      expect(restored.attempts.first.code, -21);
      expect(restored.toText(), original.toText());
    });
  });

  group('DiagnosticLog', () {
    test('keeps the newest five entries and drops older ones', () async {
      final log = DiagnosticLog();
      for (var second = 1; second <= 6; second++) {
        await log.record(_entry(seconds: second));
      }

      final entries = await log.readRecent();
      expect(entries, hasLength(5));
      expect(entries.first.time, DateTime(2026, 12, 13, 10, 0, 6));
      expect(entries.last.time, DateTime(2026, 12, 13, 10, 0, 2));
    });

    test('survives a new instance and can be cleared', () async {
      await DiagnosticLog().record(_entry(seconds: 1));

      final reloaded = await DiagnosticLog().readRecent();
      expect(reloaded, hasLength(1));
      expect(reloaded.single.attempts, hasLength(2));

      await DiagnosticLog().clear();
      expect(await DiagnosticLog().readRecent(), isEmpty);
    });

    test('treats corrupted storage as empty instead of throwing', () async {
      SharedPreferences.setMockInitialValues({
        DiagnosticLog.storageKey: 'not-json',
      });

      expect(await DiagnosticLog().readRecent(), isEmpty);
    });

    test('diagnosticsCopyText joins entries newest first', () async {
      final log = DiagnosticLog();
      await log.record(_entry(seconds: 1));
      await log.record(_entry(seconds: 2, operation: 'stop'));

      final text = diagnosticsCopyText(await log.readRecent());
      expect(text, contains('操作: stop'));
      expect(text.indexOf('操作: stop'), lessThan(text.indexOf('操作: start')));
    });
  });
}
