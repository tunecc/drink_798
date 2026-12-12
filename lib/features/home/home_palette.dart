import 'package:flutter/material.dart';

import 'home_prompt_colors.dart';

/// 首页专用视觉 token，数值与推导见
/// docs/openspec/changes/refactor-home-page-ui/design.md 的 D3/D4/D8。
///
/// 刻意不写进 AppTheme：那会连带改掉登录页与扫码页的全局默认值。
/// 每个"承载文字的面 / 文字"配对都按 WCAG 相对亮度实算过，改动数值必须
/// 同步重跑 test/features/home/home_page_ui_test.dart 的对比度断言。
abstract final class HomeT {
  // 浅色：页面本体比卡片暗一档，白卡片才浮得起来（page→card 1.174）。
  static const pageLight = Color(0xFFE4EEF8);
  static const cardLight = Color(0xFFFFFFFF);
  static const tintLight = Color(0xFFDCEBF9);
  static const bandTopLight = Color(0xFFC5E0F7);
  // α.18 的淡边压在白卡 1.133 / 本体 1.099 / 品牌带 1.079，三条全在 1.15 以下：
  // 描边画了但看不出画，"两条通道"实际只剩一档填充差。提到 α.30 才有第二条。
  static const hairlineLight = Color(0x4D7E96AE);

  // 深色：靠"抬亮"分层，但卡片必须比它真正压着的那条带也亮一档。
  // 上一版是 page #0F1417 / band #15293C / card #1A222B，带比卡片还亮，
  // 状态卡坐在带上只有 1.082，看着像被挖了个洞。现在 page < band < card，
  // 卡片永远是最亮的一块：card/band 1.189、card/page 1.303、
  // selected/card 1.198、tint/selected 1.160。
  static const pageDark = Color(0xFF0A0F14);
  static const cardDark = Color(0xFF1E2934);
  static const selectedDark = Color(0xFF283645);
  // 深色图标底与选中底必须分开：两者都取同一块时，选中条目的图标底糊成一片。
  static const tintDark = Color(0xFF31404F);
  static const bandTopDark = Color(0xFF0D1A28);
  // α.24 的旧描边压在新卡片上合成后只差 1.115，等于没画；提到 α.35 才有第二条通道。
  static const hairlineDark = Color(0x594C6076);

  // 强调面：白色标签在最浅停靠点仍有 4.80，旧 #00D4FF 只有 1.77。
  static const accentStart = Color(0xFF0277BD);
  static const accentEnd = Color(0xFF00619E);
  static const settle = HomePromptColors.warning;

  // 墨色：次要文字用 α.60，因为主题里的 black54 压在新页面本体上只有 4.44。
  static const inkLight = Color(0xDD000000);
  static const inkSecondaryLight = Color(0x99000000);
  // 顶带 #C5E0F7 比页面本体更深，标签压在上面是下限：#1565A8 只有 4.45。
  static const brandInkLight = Color(0xFF0F5C99);
  static const neutralGlyphLight = Color(0xFF5A6B7B);
  static const inkDark = Color(0xFFFFFFFF);
  static const inkSecondaryDark = Color(0xB3FFFFFF);
  static const brandInkDark = Color(0xFF64B5F6);
  static const neutralGlyphDark = Color(0xFF9AA7B4);

  // 不可用态：按 WCAG 1.4.3 属于豁免，但仍要与可用态一眼可辨。
  // 危险操作用 red800/red200 一档：Colors.red 压在白卡片上只有 3.68:1。
  // 浅色取提示条的错误色同一份，两处不能各写一个红。
  static const destructiveLight = HomePromptColors.error;
  static const destructiveDark = Color(0xFFFF8A80);

  static const disabledLight = Color(0xFFC6D3DE);
  static const disabledInkLight = Color(0xFF4A5765);
  static const disabledDark = Color(0xFF232B33);
  static const disabledInkDark = Color(0xFF9AA7B4);

  static const radiusCard = 24.0;
  static const radiusTile = 14.0;
  static const radiusChip = 12.0;
}

/// 首页表面色的按主题分支取值，避免每处都写三元判断。
class HomePalette {
  const HomePalette.dark()
    : page = HomeT.pageDark,
      card = HomeT.cardDark,
      selected = HomeT.selectedDark,
      tint = HomeT.tintDark,
      bandTop = HomeT.bandTopDark,
      hairline = HomeT.hairlineDark,
      ink = HomeT.inkDark,
      inkSecondary = HomeT.inkSecondaryDark,
      brandInk = HomeT.brandInkDark,
      neutralGlyph = HomeT.neutralGlyphDark,
      disabled = HomeT.disabledDark,
      disabledInk = HomeT.disabledInkDark,
      destructive = HomeT.destructiveDark,
      isDark = true;

  const HomePalette.light()
    : page = HomeT.pageLight,
      card = HomeT.cardLight,
      selected = HomeT.cardLight,
      tint = HomeT.tintLight,
      bandTop = HomeT.bandTopLight,
      hairline = HomeT.hairlineLight,
      ink = HomeT.inkLight,
      inkSecondary = HomeT.inkSecondaryLight,
      brandInk = HomeT.brandInkLight,
      neutralGlyph = HomeT.neutralGlyphLight,
      disabled = HomeT.disabledLight,
      disabledInk = HomeT.disabledInkLight,
      destructive = HomeT.destructiveLight,
      isDark = false;

  static HomePalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const HomePalette.dark()
      : const HomePalette.light();

  /// 小屏或大字号时收紧留白：固定 padding 配固定高度在这种尺寸会直接把
  /// 卡片顶出可视区（RenderFlex overflow），收紧一档即可回到可容纳范围。
  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 640 ||
      MediaQuery.textScalerOf(context).scale(14) > 16.8;

  final Color page;
  final Color card;
  final Color selected;
  final Color tint;
  final Color bandTop;
  final Color hairline;
  final Color ink;
  final Color inkSecondary;
  final Color brandInk;
  final Color neutralGlyph;
  final Color disabled;
  final Color disabledInk;
  final Color destructive;
  final bool isDark;

  /// 选中态是否用提亮填充表达。浅色下不换填充：当年试过的淡蓝 `#F5FAFF`
  /// 相对页面本体只有 1.118，选中反而把卡片粘回背景，所以浅色改用
  /// 描边+勾选+抬升两个通道。
  bool get selectionTintsFill => isDark;

  Color tileFill({required bool isSelected}) =>
      isSelected && selectionTintsFill ? selected : card;

  /// 选中角标的面与符号色。浅色用品牌渐变起手色压在白卡上是 4.80，
  /// 深色反过来：品牌蓝底配白勾在 #283645 上只有 2.57，所以深色改成
  /// 亮品牌蓝底配页面墨色（面 5.57、符号 8.69）。
  Color get markerFill => isDark ? brandInk : HomeT.accentStart;
  Color get markerInk => isDark ? page : Colors.white;

  LinearGradient get idleBackground => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bandTop, Color.lerp(bandTop, page, 0.55)!, page],
    stops: const [0.0, 0.42, 1.0],
  );

  LinearGradient get activeBackground => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.alphaBlend(HomeT.accentStart.withValues(alpha: 0.28), page),
      Color.alphaBlend(HomeT.accentEnd.withValues(alpha: 0.18), page),
      page,
    ],
    stops: const [0.0, 0.5, 1.0],
  );

  LinearGradient get accentFill => const LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [HomeT.accentStart, HomeT.accentEnd],
  );
}

