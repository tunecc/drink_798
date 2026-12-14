import 'package:flutter/material.dart';

/// 首页语义色：成功 / 警告 / 错误，浅色与深色各一组。
///
/// 改造前这组颜色是 GetX snackbar 的实底（白字压在上面）。轻提示统一换成顶部
/// 的水主题卡片后，它们只剩一个用途：卡片左侧圆形图标底里的图标色。卡面与
/// 正文是中性的，语义只留在图标上，所以这里的门槛是非文字对比度 3:1（图标
/// 压在自己的淡色图标底上），而不是旧的白字 4.5:1。
///
/// [warning] 和 [error] 同时是首页其它元素的语义色（结算按钮、危险操作），
/// 由 home_palette.dart 引用，页面和通知不能各写一份。
abstract final class HomePromptColors {
  static const Color warning = Color(0xFFB45309);
  static const Color error = Color(0xFFC62828);
  static const Color success = Color(0xFF2E7D32);

  /// 深色模式的取值：压在深色卡面（#1E2934）的淡色图标底上仍读得出。
  /// 错误色直接用 `HomeT.destructiveDark`，这里不重复声明。
  static const Color successDark = Color(0xFF81C784);
  static const Color warningDark = Color(0xFFFFB74D);
}
