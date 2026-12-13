import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ionicons/ionicons.dart';

import 'home_palette.dart';

/// 首页下拉刷新容器与刷新动画的稳定锚点。
const homeRefreshIndicatorKey = Key('homeRefreshIndicator');
const homeRefreshAnimationKey = Key('homeRefreshAnimation');

/// 首页下拉刷新：手势与触发判定沿用 [RefreshIndicator.noSpinner]，
/// 可见反馈由水滴水泡绘制，与“正在接水中”的水主题保持一致。
///
/// 动画只出现在内容顶部，用一个不改变布局高度的小浮层呈现；
/// 刷新完成或失败后收起，不残留。
class WaterRefreshIndicator extends StatefulWidget {
  const WaterRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  State<WaterRefreshIndicator> createState() => _WaterRefreshIndicatorState();
}

class _WaterRefreshIndicatorState extends State<WaterRefreshIndicator>
    with SingleTickerProviderStateMixin {
  RefreshIndicatorStatus? _status;
  bool _present = false;
  bool _visible = false;
  Timer? _hideTimer;
  late final AnimationController _breath;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _breath.dispose();
    super.dispose();
  }

  bool get _active =>
      _status == RefreshIndicatorStatus.armed ||
      _status == RefreshIndicatorStatus.snap ||
      _status == RefreshIndicatorStatus.refresh;

  void _handleStatus(RefreshIndicatorStatus? status) {
    if (!mounted) return;
    _hideTimer?.cancel();
    if (status == null || status == RefreshIndicatorStatus.canceled) {
      _breath.stop();
      _hide();
      return;
    }
    if (status == RefreshIndicatorStatus.done) {
      // 回调结束后淡出，不把水滴停在页面上。
      _breath.stop();
      _hide();
      return;
    }
    if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
    setState(() {
      _status = status;
      _present = true;
      _visible = true;
    });
  }

  void _hide() {
    if (!mounted) return;
    setState(() => _visible = false);
    _hideTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() => _present = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _handleStatus,
          child: widget.child,
        ),
        if (_present)
          Positioned(
            top: 2,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Semantics(
                  label: '正在刷新',
                  child: AnimatedOpacity(
                    opacity: _visible ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: AnimatedScale(
                      scale: _visible ? 1 : 0.85,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: AnimatedBuilder(
                        animation: _breath,
                        builder: (context, _) {
                          final scale =
                              _active ? 1.0 : 0.86 + _breath.value * 0.08;
                          return Transform.scale(
                            scale: scale,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              builder:
                                  (context, t, child) => Opacity(
                                    opacity: t,
                                    child: Transform.scale(
                                      scale: 0.72 + 0.28 * t,
                                      child: child,
                                    ),
                                  ),
                              child: Container(
                                key: homeRefreshAnimationKey,
                                width: 56,
                                height: 30,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: p.card,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: p.hairline,
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.ink.withValues(alpha: 0.08),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: _buildGlyph(p),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 水滴居中；刷新阶段在右侧冒出三颗与接水动画同源的小气泡。
  Widget _buildGlyph(HomePalette p) {
    return AnimatedBuilder(
      animation: _breath,
      builder: (context, _) {
        return SizedBox(
          width: 38,
          height: 26,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Icon(Ionicons.water, size: 18, color: p.brandInk),
              if (_active)
                for (var i = 0; i < 3; i++)
                  _bubble(p, (_breath.value + i / 3) % 1.0, i),
            ],
          ),
        );
      },
    );
  }

  Widget _bubble(HomePalette p, double progress, int index) {
    final size = 2.5 + index * 0.8;
    return Positioned(
      left: 24 + index * 3.0,
      bottom: 7 + progress * 13,
      child: Opacity(
        opacity: (1 - progress) * 0.55,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.brandInk),
        ),
      ),
    );
  }
}
