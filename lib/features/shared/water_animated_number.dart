import 'package:flutter/material.dart';

import '../../core/theme/water_motion.dart';

/// 数字变化时的滚动过渡文本。
///
/// 首次出现直接显示目标值（不做从 0 滚上去的假动画），之后 [value] 变化
/// 才从旧值平滑过渡到新值；减少动画开启时直接跳到新值。
class WaterAnimatedNumber extends StatefulWidget {
  const WaterAnimatedNumber({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.maxLines = 1,
    this.overflow,
    this.textAlign,
    this.textKey,
  });

  final double value;
  final String Function(double value) formatter;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  /// 需要沿用既有测试锚点时，把 key 直接挂在内部 [Text] 上。
  final Key? textKey;

  @override
  State<WaterAnimatedNumber> createState() => _WaterAnimatedNumberState();
}

class _WaterAnimatedNumberState extends State<WaterAnimatedNumber> {
  late double _from = widget.value;

  @override
  void didUpdateWidget(WaterAnimatedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _from = oldWidget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = WaterMotion.resolve(context, WaterMotion.number);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _from, end: widget.value),
      duration: duration,
      curve: WaterMotion.standard,
      builder: (context, value, _) => Text(
        widget.formatter(value),
        key: widget.textKey,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        textAlign: widget.textAlign,
      ),
    );
  }
}
