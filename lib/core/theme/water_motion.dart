import 'package:flutter/material.dart';

/// 清水主题统一的动效令牌：时长、曲线与错峰节奏。
///
/// 新增动画一律引用这里的常量，不在页面里散落裸数字，便于整体调节奏，
/// 也让「减少动画」的系统开关只有一处判断。
abstract final class WaterMotion {
  /// 按压、选中角标等即时反馈。
  static const Duration fast = Duration(milliseconds: 160);

  /// 卡片、分段控件、提示等常规状态切换。
  static const Duration normal = Duration(milliseconds: 240);

  /// 背景、强调面等较大面积的状态过渡。
  static const Duration slow = Duration(milliseconds: 360);

  /// 页面转场。
  static const Duration page = Duration(milliseconds: 320);

  /// 底部弹层进出场。
  static const Duration sheet = Duration(milliseconds: 320);

  /// 对话框进出场。
  static const Duration dialog = Duration(milliseconds: 220);

  /// 列表错峰入场的单项时长。
  static const Duration staggerItem = Duration(milliseconds: 220);

  /// 列表错峰入场相邻两项的间隔。
  static const Duration staggerStep = Duration(milliseconds: 40);

  /// 错峰序号上限：更靠后的条目不再继续累加延迟。
  static const int staggerMaxIndex = 5;

  /// 数字滚动时长。
  static const Duration number = Duration(milliseconds: 320);

  /// 骨架屏微光单次扫过时长。
  static const Duration skeleton = Duration(milliseconds: 1100);

  /// 接水水波等环境循环动画的一个周期。
  static const Duration ambient = Duration(milliseconds: 2400);

  /// 单个气泡上浮的最短/最长时长。
  static const int bubbleMinMs = 2000;
  static const int bubbleMaxMs = 5500;

  static const Curve standard = Curves.easeOutCubic;
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;

  /// 系统是否开启了「减少动画」。
  static bool reduceMotionOf(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// 减少动画开启时把时长压到零，让动画直达终态。
  static Duration resolve(BuildContext context, Duration duration) =>
      reduceMotionOf(context) ? Duration.zero : duration;

  /// 第 [index] 项的错峰延迟，超过上限后封顶。
  static Duration staggerDelay(int index) {
    final capped = index < 0
        ? 0
        : (index > staggerMaxIndex ? staggerMaxIndex : index);
    return Duration(milliseconds: staggerStep.inMilliseconds * capped);
  }

  /// 第 [index] 项错峰入场动画的总时长（延迟 + 单项时长）。
  static Duration staggerTotal(int index) =>
      staggerDelay(index) + staggerItem;
}

/// 新增组件共用的间距刻度，避免各页面各写一套魔法数。
abstract final class WaterSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}
