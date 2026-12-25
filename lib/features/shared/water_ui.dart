import 'package:flutter/material.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/theme/water_motion.dart';
import '../home/home_palette.dart';
import 'water_motion.dart';

/// 记录页与钱包页共用的水主题表面。
///
/// 颜色、圆角与渐变全部取自 [HomePalette] / [HomeT]，保证与首页是同一套
/// 视觉 token；这里只负责组合，不引入第二套配色。
List<BoxShadow> waterCardShadow(HomePalette p) => [
  BoxShadow(
    color:
        p.isDark
            ? Colors.black.withValues(alpha: 0.30)
            : HomeT.accentStart.withValues(alpha: 0.10),
    blurRadius: 18,
    offset: const Offset(0, 8),
  ),
];

/// 与首页一致的页面骨架：水主题渐变铺底 + 透明 AppBar。
///
/// AppBar 保留系统返回键，`tester.pageBack()` 与真实返回手势都不受影响。
class WaterPageScaffold extends StatelessWidget {
  const WaterPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const <Widget>[],
  });

  final String title;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final compact = HomePalette.isCompact(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.idleBackground),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: p.ink,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: compact ? 0 : 4,
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 18 : 20,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          actions: actions,
        ),
        body: body,
      ),
    );
  }
}

/// 水主题卡片。`selected` 打开描边 + 抬升 + 填充三个通道的过渡。
class WaterCard extends StatelessWidget {
  const WaterCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.selected = false,
    this.radius = HomeT.radiusCard,
    this.color,
    this.borderColor,
    this.elevated = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool selected;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final base =
        color ?? (selected && p.selectionTintsFill ? p.selected : p.card);
    final border = borderColor ?? (selected ? p.brandInk : p.hairline);
    final card = AnimatedContainer(
      duration: WaterMotion.resolve(context, WaterMotion.normal),
      curve: WaterMotion.standard,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: selected ? 1.4 : 1),
        boxShadow:
            selected
                ? [
                  BoxShadow(
                    color: HomeT.accentStart.withValues(
                      alpha: p.isDark ? 0.24 : 0.16,
                    ),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ]
                : (elevated ? waterCardShadow(p) : null),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (onTap == null) return card;
    return WaterPressable(child: card);
  }
}

/// 卡片/区块内的圆角图标底，颜色固定走 tint + brandInk。
class WaterIconBadge extends StatelessWidget {
  const WaterIconBadge({
    super.key,
    required this.icon,
    this.size = 36,
    this.color,
  });

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: p.tint, shape: BoxShape.circle),
      child: Icon(icon, size: size * 0.52, color: color ?? p.brandInk),
    );
  }
}

/// 选中角标：未选中是空心圈，选中后填充并出现对勾。
class WaterSelectionMark extends StatelessWidget {
  const WaterSelectionMark({super.key, required this.selected, this.size = 22});

  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final reduce = WaterMotion.reduceMotionOf(context);
    final motion = WaterMotion.resolve(context, WaterMotion.fast);
    return AnimatedContainer(
      duration: motion,
      curve: WaterMotion.standard,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? p.markerFill : Colors.transparent,
        border: Border.all(
          color: selected ? p.markerFill : p.hairline,
          width: 1.4,
        ),
      ),
      child: AnimatedScale(
        duration: motion,
        curve: WaterMotion.standard,
        scale: selected || reduce ? 1 : 0.6,
        child: AnimatedOpacity(
          duration: motion,
          opacity: selected ? 1 : 0,
          child: Icon(
            Ionicons.checkmark,
            size: size * 0.62,
            color: p.markerInk,
          ),
        ),
      ),
    );
  }
}

/// 小标题：左侧标题 + 可选右侧操作。
class WaterSectionHeader extends StatelessWidget {
  const WaterSectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

/// 指标块：数字为主、单位/人民币估算为辅。
class WaterMetric extends StatelessWidget {
  const WaterMetric({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final String? caption;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusTile + 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: p.inkSecondary,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: emphasized ? 20 : 17,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: p.inkSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// 轻量提示条：用于“无数据/未登录/说明”等不需要操作的状态。
class WaterHint extends StatelessWidget {
  const WaterHint({
    super.key,
    required this.text,
    this.icon = Ionicons.water_outline,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: p.inkSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: p.inkSecondary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 行内错误条：消息 + 重试按钮，替掉两页各自的三套错误样式。
class WaterInlineError extends StatelessWidget {
  const WaterInlineError({
    super.key,
    required this.message,
    required this.retryKey,
    required this.onRetry,
  });

  final String message;
  final Key retryKey;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: p.destructive.withValues(alpha: p.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
        border: Border.all(color: p.destructive.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Ionicons.alert_circle_outline, size: 18, color: p.destructive),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                color: p.destructive,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            key: retryKey,
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: p.destructive,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

/// 整页空态/错误态：图标 + 标题 + 说明 + 操作，包在同一张水主题卡片里。
class WaterStatusView extends StatelessWidget {
  const WaterStatusView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: WaterCard(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                WaterIconBadge(icon: icon, size: 56),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
                if (action != null) ...[const SizedBox(height: 18), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WaterPillOption<T> {
  const WaterPillOption({
    required this.value,
    required this.label,
    this.icon,
    this.key,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Key? key;
}

/// 与主题一致的分段选择器，替代 SegmentedButton。
///
/// key 放在可点击的 [InkWell] 上，测试可直接 tap 到对应档位。
class WaterPillTabs<T> extends StatelessWidget {
  const WaterPillTabs({
    super.key,
    required this.options,
    required this.selected,
    this.onChanged,
  });

  final List<WaterPillOption<T>> options;
  final T selected;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        // 轨道比选中 pill 暗一档：深色用 selected 铺轨、tint 抬起，
        // 浅色用 tint 铺轨、白卡抬起，两种主题下选中都像浮在上面。
        color: p.isDark ? p.selected : p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: option.key,
                    borderRadius: BorderRadius.circular(HomeT.radiusChip),
                    onTap:
                        onChanged == null
                            ? null
                            : () {
                              WaterHaptics.selection();
                              onChanged!(option.value);
                            },
                    child: AnimatedContainer(
                      duration: WaterMotion.resolve(
                        context,
                        WaterMotion.fast,
                      ),
                      curve: WaterMotion.standard,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            selected == option.value
                                ? (p.isDark ? p.tint : p.card)
                                : Colors.transparent,
                        borderRadius: BorderRadius.circular(HomeT.radiusChip),
                        boxShadow:
                            selected == option.value && !p.isDark
                                ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                                : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (option.icon != null) ...[
                            Icon(
                              option.icon,
                              size: 15,
                              color:
                                  selected == option.value
                                      ? p.brandInk
                                      : p.inkSecondary,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              option.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    selected == option.value
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                color:
                                    selected == option.value
                                        ? p.brandInk
                                        : p.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 弹层/明细里的“标签 — 值”行。
class WaterDetailRow extends StatelessWidget {
  const WaterDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: p.inkSecondary)),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: emphasized ? 16 : 13,
                fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
                color: emphasized ? p.brandInk : p.ink,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一的水主题底部弹层：圆角、顶部拖拽条、可选标题与可滚动内容。
///
/// 全项目的底部弹层（设备管理、设备详情、设置、预估水量、钱包确认）都从
/// 这里打开，圆角、遮罩、拖拽条与进出场时长保持一致。
Future<T?> showWaterSheet<T>({
  required BuildContext context,
  String? title,
  Key? surfaceKey,
  Key? grabberKey,
  bool showGrabber = true,
  required Widget child,
}) {
  final p = HomePalette.of(context);
  final duration = WaterMotion.resolve(context, WaterMotion.sheet);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    sheetAnimationStyle: AnimationStyle(
      duration: duration,
      reverseDuration: duration,
    ),
    builder: (sheetContext) {
      final viewInsets = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: Material(
          key: surfaceKey,
          color: p.card,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(HomeT.radiusCard),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showGrabber) ...[
                    Center(
                      child: Container(
                        key: grabberKey,
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.tint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (title != null) ...[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  child,
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// 弹层/设置里的水主题行：圆角底、左图标、标题与副标题、右侧操作区。
///
/// 替代默认 [ListTile]，保留整行可点与读屏语义。
class WaterSheetRow extends StatelessWidget {
  const WaterSheetRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.titleWidget,
    this.titleColor,
    this.subtitleColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    this.fill,
    this.borderRadius,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget? titleWidget;
  final Color? titleColor;
  final Color? subtitleColor;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final radius = borderRadius ?? BorderRadius.circular(HomeT.radiusTile);
    final row = Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                titleWidget ??
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: titleColor ?? p.ink,
                      ),
                    ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: subtitleColor ?? p.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    return Material(
      color: fill ?? Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? row
          : InkWell(onTap: onTap, borderRadius: radius, child: row),
    );
  }
}

/// 主操作按钮样式：品牌深蓝底，深浅色下都保持足够对比度。
ButtonStyle waterFilledButtonStyle(HomePalette p, {double vertical = 14}) =>
    FilledButton.styleFrom(
      backgroundColor: p.brandInk,
      foregroundColor: p.isDark ? p.page : Colors.white,
      disabledBackgroundColor: p.disabled,
      disabledForegroundColor: p.disabledInk,
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: vertical),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
    );

/// 次要操作按钮样式：透明底 + 主题描边。
ButtonStyle waterOutlinedButtonStyle(HomePalette p, {double vertical = 12}) =>
    OutlinedButton.styleFrom(
      foregroundColor: p.brandInk,
      side: BorderSide(color: p.hairline),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: vertical),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
    );
