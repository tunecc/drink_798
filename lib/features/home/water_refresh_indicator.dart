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
    with TickerProviderStateMixin {
  /// 内容区随手指下移的最大位移；超过后不再继续拉长。
  static const double _maxPull = 120;

  /// 内容先下移，超过这个位移才露出刷新浮层。
  static const double _overlayThreshold = 24;

  /// 手指位移到内容位移的阻尼，避免整页过于跟手。
  static const double _dragResistance = 0.45;

  /// 刷新期间内容停留的位置：给顶部浮层留出足够空间，不遮挡内容。
  static const double _holdPull = 48;

  /// 浮层隐藏后内容回位的动画时长。
  static const Duration _floatDuration = Duration(milliseconds: 300);

  RefreshIndicatorStatus? _status;
  bool _present = false;
  bool _visible = false;
  Timer? _hideTimer;
  late final AnimationController _breath;
  late final AnimationController _pull;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pull = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      lowerBound: 0,
      upperBound: _maxPull,
    );
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _breath.dispose();
    _pull.dispose();
    super.dispose();
  }

  bool get _active =>
      _status == RefreshIndicatorStatus.armed ||
      _status == RefreshIndicatorStatus.snap ||
      _status == RefreshIndicatorStatus.refresh;

  void _handleStatus(RefreshIndicatorStatus? status) {
    if (!mounted) return;
    _hideTimer?.cancel();
    if (status == RefreshIndicatorStatus.done) {
      // 刷新结束：先收起浮层，等浮层完全消失后再把内容浮回原位。
      _status = status;
      _breath.stop();
      _hide(floatAfter: true);
      return;
    }
    if (status == null || status == RefreshIndicatorStatus.canceled) {
      _status = status;
      _breath.stop();
      _settlePull();
      _hide();
      return;
    }
    _status = status;
    if (status == RefreshIndicatorStatus.drag) {
      // 拖动阶段先让内容跟手下移；浮层由位移阈值决定何时露出。
      return;
    }
    if (status == RefreshIndicatorStatus.snap ||
        status == RefreshIndicatorStatus.refresh) {
      _holdForRefresh();
    }
    _showOverlay();
  }

  /// 刷新期间把内容停在固定位置，让浮层占用顶部露出的空间。
  void _holdForRefresh() {
    if (_pull.value == _holdPull) return;
    _pull.animateTo(
      _holdPull,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  /// 内容区跟随下拉位移，超过阈值后才露出刷新浮层。
  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is OverscrollNotification) {
      // 顶部下拉时 overscroll 为负值；只跟手拖动，不跟惯性。
      if (notification.dragDetails != null && notification.overscroll < 0) {
        _extendPull(-notification.overscroll);
      }
      return false;
    }
    return false;
  }

  void _extendPull(double delta) {
    if (_status == RefreshIndicatorStatus.refresh) return;
    final next = (_pull.value + delta * _dragResistance).clamp(0.0, _maxPull);
    if (next == _pull.value) return;
    _pull.value = next;
    if (next >= _overlayThreshold) _showOverlay();
  }

  void _settlePull() {
    if (_pull.value == 0 || _pull.isAnimating) return;
    _pull.animateTo(0, curve: Curves.easeOutCubic);
  }

  void _showOverlay() {
    if (!_breath.isAnimating) _breath.repeat(reverse: true);
    if (_present && _visible) return;
    setState(() {
      _present = true;
      _visible = true;
    });
  }

  void _hide({bool floatAfter = false}) {
    if (!mounted) return;
    setState(() => _visible = false);
    _hideTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() => _present = false);
      if (floatAfter) _floatUp();
    });
  }

  /// 浮层完全隐藏后，整页内容再浮回原位。
  void _floatUp() {
    if (_pull.value == 0) return;
    _pull.animateTo(0, duration: _floatDuration, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _handleScroll,
          child: AnimatedBuilder(
            animation: _pull,
            builder:
                (context, child) => Transform.translate(
                  offset: Offset(0, _pull.value),
                  child: child,
                ),
            child: RefreshIndicator.noSpinner(
              onRefresh: widget.onRefresh,
              onStatusChange: _handleStatus,
              child: widget.child,
            ),
          ),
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
