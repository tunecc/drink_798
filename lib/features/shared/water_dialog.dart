import 'package:flutter/material.dart';

import '../../core/theme/water_motion.dart';
import '../home/home_palette.dart';

/// 统一的水主题对话框入口：淡入 + 轻微缩放，遮罩与时长走令牌。
Future<T?> showWaterDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final reduce = WaterMotion.reduceMotionOf(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: WaterMotion.resolve(context, WaterMotion.dialog),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (context, animation, _, child) {
      if (reduce) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: WaterMotion.enter,
        reverseCurve: WaterMotion.exit,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 水主题对话框面板：与卡片同源的表面、圆角与文字层级。
///
/// 外层仍是 [Dialog]，遮罩压暗与 Material 表面语义保持不变。
class WaterDialog extends StatelessWidget {
  const WaterDialog({
    super.key,
    this.title,
    this.titleWidget,
    this.content,
    this.actions = const <Widget>[],
  });

  final String? title;

  /// 需要图标 + 标题等自定义标题行时使用。
  final Widget? titleWidget;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final heading =
        titleWidget ??
        (title == null
            ? null
            : Text(
                title!,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ));

    return Dialog(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HomeT.radiusCard),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (heading != null) ...[
                DefaultTextStyle(
                  style: TextStyle(color: p.ink),
                  child: heading,
                ),
                const SizedBox(height: 12),
              ],
              if (content != null)
                Flexible(child: SingleChildScrollView(child: content)),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 12),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 4,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 对话框内的说明正文样式：主墨色，行高宽松。
TextStyle waterDialogBodyStyle(HomePalette p) =>
    TextStyle(color: p.ink, height: 1.45, fontSize: 14);

/// 对话框内的次要说明样式。
TextStyle waterDialogSecondaryStyle(HomePalette p) =>
    TextStyle(color: p.inkSecondary, height: 1.45, fontSize: 13);

/// 对话框主操作文字按钮样式（品牌墨色）。
ButtonStyle waterDialogPrimaryTextStyle(HomePalette p) =>
    TextButton.styleFrom(foregroundColor: p.brandInk);

/// 对话框危险操作文字按钮样式。
ButtonStyle waterDialogDestructiveTextStyle(HomePalette p) =>
    TextButton.styleFrom(foregroundColor: p.destructive);

/// 对话框实心主按钮样式（品牌色底，深浅色都保 4.5:1）。
ButtonStyle waterDialogFilledStyle(HomePalette p) => FilledButton.styleFrom(
  backgroundColor: p.isDark ? p.brandInk : HomeT.accentStart,
  foregroundColor: p.isDark ? p.page : Colors.white,
);
