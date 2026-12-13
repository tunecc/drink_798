import 'water_usage.dart';

/// 一个可充值/兑换的钱包端点。
class WalletAccount {
  const WalletAccount({
    required this.endpointId,
    required this.name,
    required this.ownerId,
    required this.balance,
  });

  final String endpointId;
  final String name;
  final String ownerId;
  final double balance;

  /// 钱包唯一标识：同一端点可能对应不同 owner。
  String get identity => '$endpointId\u0000$ownerId';

  String get balanceText => formatUsageYuan((balance * 1000).round());
}

/// 一个充值产品。
class RechargeProduct {
  const RechargeProduct({
    required this.id,
    required this.name,
    required this.price,
    this.originalPrice,
    required this.description,
  });

  final String id;
  final String name;
  final double price;
  final double? originalPrice;
  final String description;

  bool get hasDiscount => originalPrice != null && originalPrice! > price;

  String get displayName => normalizeRechargeText(name);

  String get priceText => formatUsageYuan((price * 1000).round());

  String? get originalPriceText => originalPrice == null
      ? null
      : formatUsageYuan((originalPrice! * 1000).round());

  /// 描述与名称语义相同时不重复展示。
  String? get displayDescription {
    final normalized = normalizeRechargeText(description);
    if (normalized.isEmpty ||
        rechargeMeaningKey(normalized) == rechargeMeaningKey(displayName)) {
      return null;
    }
    return normalized;
  }

  /// 去重键：展示名称、现价、原价与描述。
  String get displayKey =>
      '$displayName|$price|$originalPrice|${displayDescription ?? ''}';
}

/// 固定兑换档位（积分）。
const List<int> exchangeTiers = <int>[100, 1000];

/// 支付宝返回类别。
enum AlipayResultKind { success, processing, cancelled, failed }

/// 支付宝支付结果。
class AlipayOutcome {
  const AlipayOutcome(this.kind, this.message);

  final AlipayResultKind kind;
  final String message;

  bool get isSuccess => kind == AlipayResultKind.success;

  bool get isProcessing => kind == AlipayResultKind.processing;
}

/// 解析钱包列表；接口失败返回 null，空列表表示没有钱包。
///
/// 形状：`data.aw`（主钱包）与 `data.eps[]`（端点钱包）。余额依次取
/// `total`、`olCash`、`balance`，都缺失时为 0；同一端点与所有者去重。
List<WalletAccount>? parseWallets(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  if (data is! Map) {
    throw const FormatException('钱包响应缺少 data');
  }
  final entries = <Map<dynamic, dynamic>>[
    if (data['aw'] is Map) data['aw'] as Map<dynamic, dynamic>,
    if (data['eps'] is List)
      ...(data['eps'] as List).whereType<Map<dynamic, dynamic>>(),
  ];

  final wallets = <WalletAccount>[];
  final seen = <String>{};
  for (final entry in entries) {
    final wallet = _parseWallet(entry);
    if (seen.add(wallet.identity)) {
      wallets.add(wallet);
    }
  }
  return wallets;
}

WalletAccount _parseWallet(Map<dynamic, dynamic> entry) {
  final ep = entry['ep'];
  final owner = entry['owner'];
  if (ep is! Map) throw const FormatException('钱包缺少端点信息');
  if (owner is! Map) throw const FormatException('钱包缺少用户信息');
  final endpointId = _requiredString(ep['id'], '钱包缺少端点 ID');
  final name = _requiredString(ep['name'], '钱包缺少名称');
  final ownerId = _requiredString(owner['id'], '钱包缺少用户 ID');
  final balance =
      _optionalNumber(entry['total']) ??
      _optionalNumber(entry['olCash']) ??
      _optionalNumber(entry['balance']) ??
      0;
  return WalletAccount(
    endpointId: endpointId,
    name: name,
    ownerId: ownerId,
    balance: balance,
  );
}

/// 解析充值产品；接口失败返回 null，空列表表示该钱包暂无产品。
List<RechargeProduct>? parseRechargeProducts(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  if (data == null) return const <RechargeProduct>[];
  if (data is! List) {
    throw const FormatException('充值产品响应格式错误');
  }

  final products = <RechargeProduct>[];
  final seen = <String>{};
  for (final entry in data) {
    if (entry is! Map) throw const FormatException('充值产品格式错误');
    final id = _requiredString(entry['id'], '充值产品缺少 id');
    final name = _requiredString(entry['name'], '充值产品缺少名称');
    final price = _optionalNumber(entry['curPrice']);
    if (price == null) throw const FormatException('充值产品缺少价格');
    final originalPrice = _optionalNumber(entry['ogiPrice']);
    final description = entry['desc']?.toString().trim() ?? '';
    final product = RechargeProduct(
      id: id,
      name: name,
      price: price,
      originalPrice: originalPrice,
      description: description,
    );
    if (seen.add(product.displayKey)) products.add(product);
  }
  return products;
}

/// 创建订单响应中的订单号（`data` 为字符串）。
String? parseRechargeOrderId(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  final value = data is String ? data.trim() : '';
  return value.isEmpty ? null : value;
}

/// 预支付响应中的支付串（`data` 为字符串）。
String? parseAlipayPaymentString(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  final value = data is String ? data.trim() : '';
  return value.isEmpty ? null : value;
}

/// 可用积分（`data.score`）；失败、缺失或负数抛 [FormatException]。
int parseAvailableScore(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) {
    throw const FormatException('可用积分加载失败');
  }
  final data = body['data'];
  final value = data is Map ? _intOf(data['score']) : null;
  if (value == null || value < 0) {
    throw const FormatException('可用积分格式错误');
  }
  return value;
}

/// 兑换响应中的账单号（`data.sn`）。
String? parseExchangeBillId(Map<String, dynamic>? body) {
  if (body == null || _codeOf(body) != 0) return null;
  final data = body['data'];
  final value = data is Map ? data['sn']?.toString().trim() : null;
  return value == null || value.isEmpty || value == 'null' ? null : value;
}

/// 兑换账单是否确认完成：账单 id 匹配且 status=3。
bool isExchangeCompleted(Map<String, dynamic>? body, String expectedBillId) {
  if (body == null || _codeOf(body) != 0) return false;
  final data = body['data'];
  final bill = data is Map ? data['bill'] : null;
  if (bill is! Map) return false;
  return bill['id']?.toString() == expectedBillId && _intOf(bill['status']) == 3;
}

/// 查询充值订单状态；形状异常或状态未知时抛出 [FormatException]。
int parseRechargeBillStatus(
  Map<String, dynamic>? body, {
  required String orderId,
}) {
  if (body == null || _codeOf(body) != 0) {
    throw const FormatException('充值订单暂不可用，请稍后查询');
  }
  final data = body['data'];
  final bill = data is Map ? data['bill'] : null;
  if (bill is! Map) {
    throw const FormatException('充值订单暂不可用，请稍后查询');
  }
  if (bill['id']?.toString() != orderId) {
    throw const FormatException('充值订单不匹配，请重新查询');
  }
  final status = _intOf(bill['status']);
  if (status == null || !const [1, 2, 3, 4, 5, 9].contains(status)) {
    throw const FormatException('充值订单状态暂不可用，请稍后查询');
  }
  return status;
}

/// 校验兑换份数：档位固定、份数大于 0 且不超过可用积分。
int? exchangeTotalScore({
  required int unitScore,
  required int quantity,
  required int available,
}) {
  if (!exchangeTiers.contains(unitScore) || quantity <= 0) return null;
  if (quantity > available ~/ unitScore) return null;
  return unitScore * quantity;
}

/// 兑换请求体：`{"ep":{"id":endpointId},"score":score,"type":1}`。
Map<String, dynamic> exchangeRequestBody({
  required String endpointId,
  required int score,
}) {
  return {
    'ep': {'id': endpointId},
    'score': score,
    'type': 1,
  };
}

/// 创建充值订单请求体。
Map<String, dynamic> rechargeOrderBody({
  required String endpointId,
  required String ownerId,
  required String productId,
}) {
  return {
    'cata': 1,
    'contact': {'id': ownerId},
    'ep': {'id': endpointId},
    'note': '钱包充值',
    'owner': {'id': ownerId},
    'prds': [
      {'id': productId, 'count': 1},
    ],
  };
}

/// 产品文本归一化：去空白、去掉无意义的小数 0。
String normalizeRechargeText(String raw) {
  return raw
      .trim()
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAllMapped(
        RegExp(r'(\d+)\.0+(?=\D|$)'),
        (match) => match.group(1) ?? '',
      );
}

/// 产品语义键：忽略“充值”“充值卡”“元”等修饰。
String rechargeMeaningKey(String raw) {
  var key = normalizeRechargeText(raw);
  if (key.startsWith('充值')) key = key.substring(2);
  if (key.endsWith('充值卡')) {
    key = key.substring(0, key.length - 3);
  }
  if (key.endsWith('元')) key = key.substring(0, key.length - 1);
  return key;
}

int _codeOf(Map<String, dynamic> body) => _intOf(body['code']) ?? -999;

String _requiredString(Object? value, String message) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) throw FormatException(message);
  return text;
}

double? _optionalNumber(Object? value) {
  if (value == null) return null;
  if (value is num) {
    final parsed = value.toDouble();
    return parsed.isFinite ? parsed : null;
  }
  final parsed = double.tryParse('$value');
  return parsed == null || !parsed.isFinite ? null : parsed;
}

int? _intOf(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}
