/// 官方 `DeviceMode` 枚举中 `mode` 码与中文名的映射。
///
/// 数据来自官方 APK（`com.ilife.lib.coremodel.data.enums.DeviceMode`）的
/// 静态初始化：同一个码在洗衣/烘干等设备族里含义固定，官方界面直接显示
/// 这些中文名。未收录的码不隐藏通道，回退为「模式 {code}」。
const Map<int, String> deviceModeLabels = {
  11: '脱水',
  12: '快洗',
  13: '标准',
  14: '大物',
  81: '加时',
  82: '快烘',
  83: '标准',
  84: '大物',
  91: '脱水',
  92: '快洗',
  93: '标准',
  94: '精洗',
  101: '查询工单、取件',
  62: '自助消费机登录',
};

/// 把 `DevicePart.mode` 转成用户可读标签；未知码保留可追溯性。
String deviceModeLabel(int mode) => deviceModeLabels[mode] ?? '模式 $mode';
