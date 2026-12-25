import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/water_motion.dart';

/// 关键交互的触感反馈入口，统一走系统 [HapticFeedback]。
abstract final class WaterHaptics {
  /// 选择设备、切换分段等轻选择。
  static void selection() => unawaited(HapticFeedback.selectionClick());

  /// 普通按钮轻触。
  static void light() => unawaited(HapticFeedback.lightImpact());

  /// 开始/结算等主操作。
  static void medium() => unawaited(HapticFeedback.mediumImpact());

  /// 操作成功（结算完成、保存成功等）。
  static void success() => unawaited(HapticFeedback.mediumImpact());

  /// 警示或失败。
  static void warning() => unawaited(HapticFeedback.heavyImpact());
}

/// 清水主题页面转场：淡入 + 轻微上移，时长与曲线来自 [WaterMotion]。
///
/// 系统开启减少动画时取消位移与淡入，页面直接呈现。
PageRouteBuilder<T> waterRoute<T>(BuildContext context, Widget page) {
  final reduce = WaterMotion.reduceMotionOf(context);
  return PageRouteBuilder<T>(
    transitionDuration: WaterMotion.resolve(context, WaterMotion.page),
    reverseTransitionDuration: WaterMotion.resolve(context, WaterMotion.page),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (reduce) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: WaterMotion.enter,
        reverseCurve: WaterMotion.exit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 以统一转场打开页面。
Future<T?> waterPush<T>(BuildContext context, Widget page) {
  return Navigator.of(context).push<T>(waterRoute<T>(context, page));
}

/// 按压反馈：按下时轻微缩放，松手回弹。
///
/// 用 [Listener] 监听指针而不是拦截手势，子级 [InkWell]/按钮的点击与波纹
/// 原样保留。减少动画开启时不缩放。
class WaterPressable extends StatefulWidget {
  const WaterPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<WaterPressable> createState() => _WaterPressableState();
}

class _WaterPressableState extends State<WaterPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = WaterMotion.reduceMotionOf(context);
    final scale = _pressed && !reduce ? widget.pressedScale : 1.0;
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: scale,
        duration: WaterMotion.resolve(context, WaterMotion.fast),
        curve: WaterMotion.standard,
        child: widget.child,
      ),
    );
  }
}

/// 列表/卡片错峰入场：淡入并轻微上移，只播一次。
///
/// 延迟用 [Interval] 编码在单个动画里，不额外挂计时器；减少动画开启时
/// 直接显示终态，不创建动画控制器。
class WaterStaggeredEntrance extends StatefulWidget {
  const WaterStaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.enabled = true,
  });

  final int index;
  final Widget child;
  final bool enabled;

  @override
  State<WaterStaggeredEntrance> createState() => _WaterStaggeredEntranceState();
}

class _WaterStaggeredEntranceState extends State<WaterStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.enabled || WaterMotion.reduceMotionOf(context)) return;
    final total = WaterMotion.staggerTotal(widget.index);
    final controller = AnimationController(vsync: this, duration: total);
    _controller = controller;
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    final total = WaterMotion.staggerTotal(widget.index).inMilliseconds;
    final delay = WaterMotion.staggerDelay(widget.index).inMilliseconds;
    final begin = total == 0 ? 0.0 : delay / total;
    final animation = CurvedAnimation(
      parent: controller,
      curve: Interval(begin, 1, curve: WaterMotion.enter),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(animation),
        child: widget.child,
      ),
    );
  }
}
