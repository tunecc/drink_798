import 'device_part.dart';

/// 设备数据模型
class DeviceModel {
  /// `status` / `geneStatus` 缺失时的占位值，避免与真实的 0（离线）混淆。
  static const int unknownStatus = -1;

  final String id;
  final String name;
  String? note; // 用户备注

  /// 服务端备注（`DeviceInfo.memo`），与本地 [note] 互不覆盖。
  final String? memo;

  /// 省略省市区重复项的完整地址；无地址时为 null。
  final String? address;

  /// 计价单位（`DeviceModelInfo.unit`），如「升」；缺失时为 null。
  final String? unit;

  /// 链路状态：0 离线，正数在线，[unknownStatus] 未知。
  final int status;

  /// 业务状态：98 禁用，99 空闲，[unknownStatus] 未知。
  final int geneStatus;

  /// 通道（出水口）配置；服务端未下发时为空。
  final List<DevicePart> parts;

  DeviceModel({
    required this.id,
    required this.name,
    this.note,
    this.memo,
    this.address,
    this.unit,
    this.status = unknownStatus,
    this.geneStatus = unknownStatus,
    this.parts = const [],
  });

  factory DeviceModel.fromJson(Map<String, dynamic> json) {
    final rawParts = json['parts'];
    return DeviceModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      note: _nonEmpty(json['note']),
      memo: _nonEmpty(json['memo']),
      address: _nonEmpty(json['address']),
      unit: _nonEmpty(json['unit']),
      status: _asInt(json['status']),
      geneStatus: _asInt(json['geneStatus']),
      parts:
          rawParts is List
              ? rawParts
                  .whereType<Map>()
                  .map((e) => DevicePart.fromJson(Map<String, dynamic>.from(e)))
                  .toList()
              : const [],
    );
  }

  /// 列表与详情统一使用的显示名：本地备注优先。
  String get displayName => note?.isNotEmpty == true ? note! : formattedName;

  bool get hasParts => parts.isNotEmpty;

  bool get isOffline => status == 0;

  bool get isDisabled => geneStatus == 98;

  /// 详情页展示的设备状态文案。
  String get statusLabel {
    if (isDisabled) return '已禁用';
    if (status == 0) return '离线';
    if (status > 0) return '在线';
    return '未知';
  }

  /// 格式化设备名称 (如: "1栋101" -> "1-101")
  String get formattedName {
    if (name.contains("栋")) {
      return name.replaceAll("栋", "-");
    }
    return name;
  }

  static String? _nonEmpty(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? unknownStatus;
    return unknownStatus;
  }
}
