import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';

class _ProbeAdapter implements HttpClientAdapter {
  _ProbeAdapter(this.body);

  final String body;
  RequestOptions? captured;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured = options;
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _ProbeThrowingAdapter implements HttpClientAdapter {
  RequestOptions? captured;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured = options;
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      message: 'offline',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'drink_water_app_token':
          '{"uid":"session-uid","eid":"session-eid","token":"session-token"}',
      'drink_water_app_is_login': true,
    });
  });

  group('DrinkApiService.probeToken', () {
    test('probes an accepted token and returns uid, phone, and name', () async {
      final adapter = _ProbeAdapter(
        '{"code":0,"data":{"account":{"id":"u1","eid":"e1","pn":"13800138000","name":"Alice"}}}',
      );
      final api = DrinkApiService()..setHttpClientAdapter(adapter);

      final result = await api.probeToken('imported-token');

      expect(result.valid, isTrue);
      expect(result.uid, 'u1');
      expect(result.eid, 'e1');
      expect(result.phone, '13800138000');
      expect(result.name, 'Alice');
    });

    test('rejects a code-0 response with a null account', () async {
      final api = DrinkApiService()
        ..setHttpClientAdapter(
          _ProbeAdapter('{"code":0,"data":{"account":null}}'),
        );

      final result = await api.probeToken('bad-token');

      expect(result.valid, isFalse);
      expect(result.failure, TokenProbeFailure.rejected);
    });

    test('maps -99 to the expired failure', () async {
      final api = DrinkApiService()
        ..setHttpClientAdapter(
          _ProbeAdapter('{"code":-99,"msg":"登录已过期","data":{}}'),
        );

      final result = await api.probeToken('expired-token');

      expect(result.valid, isFalse);
      expect(result.failure, TokenProbeFailure.expired);
      expect(result.message, '登录已过期');
    });

    test('maps -98 to the rate-limited failure', () async {
      final api = DrinkApiService()
        ..setHttpClientAdapter(
          _ProbeAdapter('{"code":-98,"msg":"请求过于频繁","data":{}}'),
        );

      final result = await api.probeToken('limited-token');

      expect(result.valid, isFalse);
      expect(result.failure, TokenProbeFailure.rateLimited);
    });

    test('accepts string-encoded -99 and -98 codes', () async {
      final expired = DrinkApiService()
        ..setHttpClientAdapter(_ProbeAdapter('{"code":"-99"}'));
      expect(
        (await expired.probeToken('expired-token')).failure,
        TokenProbeFailure.expired,
      );

      final limited = DrinkApiService()
        ..setHttpClientAdapter(_ProbeAdapter('{"code":"-98"}'));
      expect(
        (await limited.probeToken('limited-token')).failure,
        TokenProbeFailure.rateLimited,
      );
    });

    test('maps transport errors to unreachable', () async {
      final api = DrinkApiService()
        ..setHttpClientAdapter(_ProbeThrowingAdapter());

      final result = await api.probeToken('any-token');

      expect(result.valid, isFalse);
      expect(result.failure, TokenProbeFailure.unreachable);
    });

    test('sends the imported token instead of the current session token', () async {
      final adapter = _ProbeAdapter('{"code":0,"data":{"account":{"id":"u1"}}}');
      final api = DrinkApiService()..setHttpClientAdapter(adapter);

      await api.probeToken('imported-token');

      expect(adapter.captured?.headers['Authorization'], 'imported-token');
      expect(adapter.captured?.headers['Authorization'], isNot('session-token'));
    });
  });
}
