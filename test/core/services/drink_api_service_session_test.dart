import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drink_water_app/core/services/account_store.dart';
import 'package:drink_water_app/core/services/drink_api_service.dart';

const _legacyToken =
    '{"uid":"87654321abcdefgh","eid":"e1","token":"abcdefgh12345678"}';

/// 返回固定 JSON 的 adapter；`statusCode` 用来模拟传输层之外的错误。
class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.body);

  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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

/// 模拟网络不可达。
class _ThrowingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      message: 'boom',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('getDeviceList session handling', () {
    late DrinkApiService api;
    late List<String> expiredTokens;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        AccountStore.legacyTokenKey: _legacyToken,
        AccountStore.legacyLoginKey: true,
      });
      api = DrinkApiService();
      api.applyCredentials(
        uid: '87654321abcdefgh',
        eid: 'e1',
        token: 'abcdefgh12345678',
      );
      expiredTokens = [];
      api.onSessionExpired = expiredTokens.add;
    });

    tearDown(() {
      api.onSessionExpired = null;
    });

    test('a -99 response reports expiry but keeps the stored credentials',
        () async {
      api.setHttpClientAdapter(_JsonAdapter('{"code":-99,"msg":"expired"}'));

      final devices = await api.getDeviceList();

      expect(devices, [
        {'id': 'error', 'name': '登录已过期'},
      ]);
      expect(expiredTokens, ['abcdefgh12345678']);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(AccountStore.legacyTokenKey),
        _legacyToken,
        reason: '失效只上报，账号仍可由用户管理或重新检测',
      );
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
    });

    test('a null account reports expiry without clearing credentials',
        () async {
      api.setHttpClientAdapter(
        _JsonAdapter('{"code":0,"data":{"account":null}}'),
      );

      final devices = await api.getDeviceList();

      expect(devices.single['id'], 'error');
      expect(expiredTokens, ['abcdefgh12345678']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
    });

    test('a transport error keeps the session state untouched', () async {
      api.setHttpClientAdapter(_ThrowingAdapter());

      final devices = await api.getDeviceList();

      expect(devices, isEmpty);
      expect(expiredTokens, isEmpty, reason: '网络失败不代表 Token 失效');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
      expect(prefs.getString(AccountStore.legacyTokenKey), _legacyToken);
    });

    test('a server error body is not treated as an expired session', () async {
      api.setHttpClientAdapter(
        _JsonAdapter('{"code":500,"msg":"server error"}'),
      );

      final devices = await api.getDeviceList();

      expect(devices, isEmpty);
      expect(expiredTokens, isEmpty, reason: '5xx 不等于 Token 失效');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AccountStore.legacyLoginKey), isTrue);
    });

    test('a valid response returns the devices in display order', () async {
      api.setHttpClientAdapter(_JsonAdapter(
        '{"code":0,"data":{"account":{"uid":"u"},"favos":'
        '[{"id":1,"name":"1栋101"},{"id":2,"name":"1栋102"}]}}',
      ));

      final devices = await api.getDeviceList();

      expect(devices, [
        {'id': '2', 'name': '1栋102'},
        {'id': '1', 'name': '1栋101'},
      ]);
      expect(expiredTokens, isEmpty);
    });

    test('a device summary carries detail fields when present', () async {
      api.setHttpClientAdapter(_JsonAdapter(
        '{"code":0,"data":{"account":{"uid":"u"},"favos":[{"id":3,'
        '"name":"3栋303","memo":"一楼大厅","status":1,"gene":{"status":99},'
        '"addr":{"prov":"广东省","city":"深圳市","dist":"南山区",'
        '"detail":"科技园1栋"},'
        '"bm":{"unit":"升","parts":[{"name":"常温","rate":0.2,"mode":13}]}}]}}',
      ));

      final devices = await api.getDeviceList();

      expect(devices.single, {
        'id': '3',
        'name': '3栋303',
        'memo': '一楼大厅',
        'address': '广东省深圳市南山区科技园1栋',
        'status': 1,
        'geneStatus': 99,
        'unit': '升',
        'parts': [
          {'name': '常温', 'rate': 0.2, 'mode': 13},
        ],
      });
    });
  });
}
