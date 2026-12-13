import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/services/drink_api_service.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  String responseBody = '{"code":0,"data":{}}';
  final Map<String, String> responseBodyByPath = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.uri.path;
    final body = responseBodyByPath.entries
        .where((entry) => path.contains(entry.key))
        .map((entry) => entry.value)
        .firstOrNull;
    return ResponseBody.fromString(
      body ?? responseBody,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CapturingAdapter adapter;
  late DrinkApiService api;

  setUp(() {
    adapter = _CapturingAdapter();
    api = DrinkApiService();
    api.setHttpClientAdapter(adapter);
  });

  test('main-token score requests use ApplicationType 1,5', () async {
    adapter.responseBodyByPath['/acc/score/mission-lst'] =
        '{"code":0,"data":{"accScoreRsp":{"validScore":1}}}';

    final result = await api.scoreOverviewForToken('main-token');

    expect(result.success, isTrue);
    final request = adapter.requests.single;
    expect(request.uri.path, '/api/v1/acc/score/mission-lst');
    expect(request.headers['Authorization'], 'main-token');
    expect(request.headers['ApplicationType'], '1,5');
    expect(request.headers['VersionCode'], '3.1.8');
  });

  test('app-token bill requests use 1,1 and page parameters', () async {
    adapter.responseBodyByPath['/bill/lst-owner'] =
        '{"code":0,"data":[]}';

    await api.billListForToken('app-token', page: 2);

    final request = adapter.requests.single;
    expect(request.uri.path, '/api/v1/bill/lst-owner');
    expect(request.queryParameters['page'], 2);
    expect(request.queryParameters['size'], 20);
    expect(request.headers['Authorization'], 'app-token');
    expect(request.headers['ApplicationType'], '1,1');
    expect(request.headers['VersionCode'], '3.1.9');
    expect(request.headers['User-Agent'], 'Android_ilife798_3.1.9');
  });

  test('recharge order and exchange post the expected JSON bodies', () async {
    adapter.responseBodyByPath['/bill/save'] =
        '{"code":0,"data":"order-1"}';
    adapter.responseBodyByPath['/acc/score/score-use'] =
        '{"code":0,"data":{"sn":"bill-1"}}';

    final order = await api.createRechargeOrderForToken('app-token', {
      'cata': 1,
      'ep': {'id': 'ep-1'},
    });
    final exchange = await api.exchangeScoreForToken('app-token', {
      'ep': {'id': 'ep-1'},
      'score': 3000,
      'type': 1,
    });

    expect(order.data, 'order-1');
    expect(exchange.data, {'sn': 'bill-1'});
    final orderRequest = adapter.requests[0];
    final exchangeRequest = adapter.requests[1];
    expect(orderRequest.method, 'POST');
    expect(orderRequest.uri.path, '/api/v1/bill/save');
    expect(orderRequest.headers['ApplicationType'], '1,1');
    expect(orderRequest.data, {
      'cata': 1,
      'ep': {'id': 'ep-1'},
    });
    expect(exchangeRequest.method, 'POST');
    expect(exchangeRequest.uri.path, '/api/v1/acc/score/score-use');
    expect(exchangeRequest.data, {
      'ep': {'id': 'ep-1'},
      'score': 3000,
      'type': 1,
    });
  });

  test('prepay passes the order id and parses the payment string', () async {
    adapter.responseBodyByPath['/trans/prepay/21'] =
        '{"code":0,"data":"alipay-order"}';

    final result = await api.prepayAlipayForToken('app-token', 'order 1');

    expect(result.data, 'alipay-order');
    final request = adapter.requests.single;
    expect(request.uri.path, '/api/v1/trans/prepay/21');
    expect(request.queryParameters['id'], 'order 1');
  });

  test('recharge products use the documented filter parameters', () async {
    adapter.responseBodyByPath['/prd/lst'] = '{"code":0,"data":[]}';

    await api.rechargeProductsForToken('app-token', 'ep-1');

    final request = adapter.requests.single;
    expect(request.uri.path, '/api/v1/prd/lst');
    expect(request.queryParameters, {
      'eid': 'ep-1',
      'type': 1,
      'status': 1,
      'all': false,
      'did': '',
      'page': 0,
      'size': 100,
      'hasCount': false,
    });
  });

  test('server -99 is exposed as session expiry', () async {
    adapter.responseBody = '{"code":-99,"msg":"登录已过期"}';

    final result = await api.appScoreForToken('app-token');

    expect(result.success, isFalse);
    expect(result.code, -99);
    expect(result.isSessionExpired, isTrue);
  });

  test('empty token sends no request and reports missing login', () async {
    final result = await api.walletOwnerForToken('');

    expect(result.success, isFalse);
    expect(result.message, '缺少登录信息');
    expect(adapter.requests, isEmpty);
  });
}
