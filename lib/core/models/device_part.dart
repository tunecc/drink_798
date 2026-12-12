/// 设备的通道（出水口）配置。
///
/// 字段来自 `GET /ui/app/master` → `favos[*].bm.parts[*]`，与官方
/// `DevicePartInfo` 一一对应：
/// - [name] 通道名称
/// - [rate] 单价，官方按 `￥` + 原值展示
/// - [mode] 模式码，与官方 `DeviceMode` 枚举比较
/// - [maxT] 最长可用时长（分钟），缺失为 [unknownInt]
/// - [whetherOrNotToCheck] 是否可选
class DevicePart {
  const DevicePart({
    required this.name,
    required this.rate,
    required this.mode,
    this.maxT = unknownInt,
    this.whetherOrNotToCheck = false,
  });

  /// 服务端没有给出该字段时的占位值，避免和真实的 0 混淆。
  static const int unknownInt = -1;

  final String name;
  final double rate;
  final int mode;
  final int maxT;
  final bool whetherOrNotToCheck;

  factory DevicePart.fromJson(Map<String, dynamic> json) {
    return DevicePart(
      name: _asString(json['name']),
      rate: _asDouble(json['rate']),
      mode: _asInt(json['mode']),
      maxT: _asInt(json['maxT']),
      whetherOrNotToCheck: _asBool(json['whetherOrNotToCheck']),
    );
  }

  static String _asString(dynamic value) =>
      value == null ? '' : value.toString().trim();

  static double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? unknownInt;
    return unknownInt;
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value == 'true' || value == '1';
    return false;
  }
}
