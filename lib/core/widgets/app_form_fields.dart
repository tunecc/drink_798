import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/home/home_palette.dart';

/// 登录页与其它页面共用的表单控件。
///
/// 颜色与圆角统一走清水主题令牌（[HomePalette] / [HomeT]）：输入框填充取
/// 页面本体色、描边取 hairline、聚焦取品牌墨，明暗两套都保持 4.5:1 对比度；
/// 主按钮用品牌深一档的实色底，避免白字在浅色主题下掉到 4.5 以下。
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hintText,
    this.keyboardType,
    this.maxLength,
    this.inputFormatters,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.autofocus = false,
    this.maxLines = 1,
    this.textInputAction,
    this.textAlign = TextAlign.start,
    this.textStyle,
  });
  final TextEditingController controller;
  final String? label;
  final String? hintText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final bool autofocus;
  final int maxLines;
  final TextInputAction? textInputAction;

  /// 验证码一类需要居中大字号的输入框可在此覆盖文本样式。
  final TextStyle? textStyle;

  /// 输入文本与占位符的水平对齐。
  final TextAlign textAlign;

  static const double cornerRadius = 16;

  /// 标签与输入框的间距，页面内所有带标签的字段共用。
  static const double labelGap = 8;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final resolvedStyle =
        textStyle ??
        TextStyle(fontSize: 16, color: p.ink, fontWeight: FontWeight.w500);

    final field = TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      obscureText: obscureText,
      autofocus: autofocus,
      maxLines: maxLines,
      textInputAction: textInputAction,
      textAlign: textAlign,
      style: resolvedStyle,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: resolvedStyle.copyWith(
          color: p.inkSecondary,
          fontWeight: FontWeight.w400,
          // copyWith 会忽略 null 参数，必须显式给 0，否则 hint 会继承
          // 验证码那种大字距，占位符看起来像已输入内容。
          letterSpacing: 0,
        ),
        counterText: '',
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, color: p.neutralGlyph),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: p.page,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: p.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: p.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: p.brandInk, width: 2),
        ),
      ),
    );

    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label!),
        const SizedBox(height: labelGap),
        field,
      ],
    );
  }
}

/// 字段标签。需要把标签放在非输入框控件上方时（例如同行的验证码图片）
/// 也用它，避免页面里出现第二份标签样式。
class AppFieldLabel extends StatelessWidget {
  const AppFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: p.ink,
      ),
    );
  }
}

/// 页面主行动按钮：全宽、固定高度，加载态禁用点击并显示进度指示。
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.loading = false,
    this.height = 56,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: p.isDark ? p.brandInk : HomeT.accentStart,
          foregroundColor: p.isDark ? p.page : Colors.white,
          disabledBackgroundColor: p.disabled,
          disabledForegroundColor: p.disabledInk,
          minimumSize: Size(0, height),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTextField.cornerRadius),
          ),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          child: loading
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.isDark ? p.page : Colors.white,
                  ),
                )
              : child,
        ),
      ),
    );
  }
}
