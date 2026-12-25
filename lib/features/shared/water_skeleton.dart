import 'package:flutter/material.dart';

import '../../core/theme/water_motion.dart';
import '../home/home_palette.dart';

/// 骨架屏基础色与高光色：明暗两套都与页面本体、卡片有两档可辨差异。
abstract final class WaterSkeletonColors {
  static const Color baseLight = Color(0xFFC9D9EA);
  static const Color highlightLight = Color(0xFFEAF2FA);
  static const Color baseDark = Color(0xFF31404F);
  static const Color highlightDark = Color(0xFF41556A);

  static Color base(HomePalette p) => p.isDark ? baseDark : baseLight;
  static Color highlight(HomePalette p) =>
      p.isDark ? highlightDark : highlightLight;
}

class _WaterSkeletonScope extends InheritedWidget {
  const _WaterSkeletonScope({
    required this.shimmer,
    required this.reduce,
    required super.child,
  });

  final Animation<double> shimmer;
  final bool reduce;

  static _WaterSkeletonScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WaterSkeletonScope>();

  @override
  bool updateShouldNotify(_WaterSkeletonScope oldWidget) =>
      shimmer != oldWidget.shimmer || reduce != oldWidget.reduce;
}

/// 骨架屏容器：为内部的 [WaterSkeletonBox] 提供一次微光扫过。
///
/// 微光只播一次（有限动画），减少动画开启时直接显示静态底色。
class WaterSkeleton extends StatefulWidget {
  const WaterSkeleton({super.key, required this.child});

  final Widget child;

  @override
  State<WaterSkeleton> createState() => _WaterSkeletonState();
}

class _WaterSkeletonState extends State<WaterSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: WaterMotion.skeleton,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (WaterMotion.reduceMotionOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = WaterMotion.reduceMotionOf(context);
    return _WaterSkeletonScope(
      shimmer: _controller,
      reduce: reduce,
      child: widget.child,
    );
  }
}

/// 骨架屏色块：未套 [WaterSkeleton] 或减少动画时是静态底色。
class WaterSkeletonBox extends StatelessWidget {
  const WaterSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = HomeT.radiusChip,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final base = WaterSkeletonColors.base(p);
    final scope = _WaterSkeletonScope.maybeOf(context);

    Widget box(Color color) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    if (scope == null || scope.reduce) return box(base);

    final highlight = WaterSkeletonColors.highlight(p);
    return AnimatedBuilder(
      animation: scope.shimmer,
      builder: (context, _) {
        final pos = -0.3 + 1.6 * scope.shimmer.value;
        final left = (pos - 0.3).clamp(0.0, 1.0);
        final mid = pos.clamp(0.0, 1.0);
        final right = (pos + 0.3).clamp(0.0, 1.0);
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              colors: [base, highlight, base],
              stops: [
                left <= mid ? left : mid,
                mid,
                right >= mid ? right : mid,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 列表页通用骨架：顶部摘要块 + 若干条目块，可滚动，避免小屏溢出。
class WaterListSkeleton extends StatelessWidget {
  const WaterListSkeleton({
    super.key,
    this.itemCount = 4,
    this.showSummary = true,
    this.itemHeight = 76,
    this.summaryHeight = 88,
  });

  final int itemCount;
  final bool showSummary;
  final double itemHeight;
  final double summaryHeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '加载中',
      child: WaterSkeleton(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          children: [
            if (showSummary) ...[
              WaterSkeletonBox(
                height: summaryHeight,
                radius: HomeT.radiusCard,
              ),
              const SizedBox(height: 14),
            ],
            for (var i = 0; i < itemCount; i++) ...[
              WaterSkeletonBox(height: itemHeight, radius: HomeT.radiusTile),
              if (i != itemCount - 1) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

/// 首屏加载骨架：减少动画时只给静态块，不启动任何控制器。
bool isWaterReduceMotion(BuildContext context) =>
    WaterMotion.reduceMotionOf(context);
