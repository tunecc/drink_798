import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/account.dart';
import '../../core/utils/account_display.dart';
import '../../core/utils/score_money.dart';
import '../home/home_palette.dart';
import '../login/login_page.dart';
import '../shared/water_animated_number.dart';
import '../shared/water_dialog.dart';
import '../shared/water_motion.dart';
import '../shared/water_notice.dart';
import '../shared/water_skeleton.dart';
import 'account_controller.dart';

const accountPageKey = Key('accountPage');
const accountBackKey = Key('accountBack');
const accountAddCardKey = Key('accountAddCard');
const accountPhoneAddKey = Key('accountPhoneAdd');
const accountImportButtonKey = Key('accountImportButton');
const accountEmptyKey = Key('accountEmpty');
const accountRenameFieldKey = Key('accountRenameField');
const accountImportFieldKey = Key('accountImportField');

// 徽章沿用实算过的深色品牌蓝/红：浅色 primary 蓝压白字只有 3.12:1。
const _badgeBlueLight = Color(0xFF0F5C99);
const _badgeRedLight = Color(0xFFC62828);
const _badgeRedDark = Color(0xFFEF9A9A);

Key accountTileKey(String id) => Key('accountTile-$id');
Key accountAvatarKey(String id) => Key('accountAvatar-$id');
Key accountCurrentBadgeKey(String id) => Key('accountCurrentBadge-$id');
Key accountStatusKey(String id) => Key('accountStatus-$id');
Key accountMainTokenKey(String id) => Key('accountMainToken-$id');
Key accountAppTokenKey(String id) => Key('accountAppToken-$id');
Key accountCopyKey(String id) => Key('accountCopy-$id');
Key accountRenameKey(String id) => Key('accountRename-$id');
Key accountRecheckKey(String id) => Key('accountRecheck-$id');
Key accountDeleteKey(String id) => Key('accountDelete-$id');
Key accountBalanceStripKey(String id) => Key('accountBalanceStrip-$id');
Key accountWalletBalanceKey(String id) => Key('accountWalletBalance-$id');
Key accountScoreBalanceKey(String id) => Key('accountScoreBalance-$id');
Key accountBalanceLoadingKey(String id) => Key('accountBalanceLoading-$id');

String _formatScore(int score) {
  final text = score.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }
  return buffer.toString();
}

/// 账号页卡片共用的轻阴影：浅色偏品牌蓝，深色用纯黑避免发灰。
List<BoxShadow> _cardShadow(HomePalette p) => [
  BoxShadow(
    color: p.isDark
        ? Colors.black.withValues(alpha: 0.30)
        : HomeT.accentStart.withValues(alpha: 0.10),
    blurRadius: 18,
    offset: const Offset(0, 8),
  ),
];

/// 对话框内输入框的统一样式：页面本体底、hairline 描边、品牌墨聚焦。
InputDecoration _dialogFieldDecoration(HomePalette p, {String? hintText}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(HomeT.radiusChip),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(color: p.inkSecondary),
    filled: true,
    fillColor: p.page,
    border: border(p.hairline),
    enabledBorder: border(p.hairline),
    focusedBorder: border(p.brandInk, 1.6),
  );
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, this.loginPageBuilder});

  /// 供测试注入一个轻量登录页；生产代码使用真实短信登录页。
  final Widget Function(VoidCallback onSuccess)? loginPageBuilder;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final AccountController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        Get.isRegistered<AccountController>()
            ? Get.find<AccountController>()
            : Get.put(AccountController());
    _controller.reloadAccounts();
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);

    return Scaffold(
      key: accountPageKey,
      backgroundColor: p.page,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, p),
            Expanded(
              child: Obx(() {
                final accounts = _controller.accounts;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    _buildAddAccountCard(context, p),
                    const SizedBox(height: 14),
                    if (accounts.isEmpty)
                      _buildEmptyCard(context, p)
                    else
                      for (final (index, account) in accounts.indexed) ...[
                        WaterStaggeredEntrance(
                          index: index,
                          child: _AccountTile(
                            account: account,
                            balance: _controller.balances[account.id],
                            isCurrent:
                                account.id == _controller.currentAccountId,
                            onSelect: () {
                              WaterHaptics.selection();
                              _controller.select(account.id);
                            },
                            onCopy: () {
                              WaterHaptics.light();
                              _controller.copyToken(account);
                            },
                            onRename: () {
                              WaterHaptics.light();
                              _showRenameDialog(context, account);
                            },
                            onRecheck: () => _recheck(account.id),
                            onDelete: () {
                              WaterHaptics.light();
                              _showDeleteDialog(context, account);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  /// 与首页顶部一致：tint 圆底返回键 + 单行标题，替代 Material AppBar。
  Widget _buildHeader(BuildContext context, HomePalette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          WaterPressable(
            child: IconButton(
              key: accountBackKey,
              tooltip: '返回',
              onPressed: () {
                WaterHaptics.light();
                Navigator.of(context).maybePop();
              },
              style: IconButton.styleFrom(
                backgroundColor: p.tint,
                foregroundColor: p.brandInk,
                minimumSize: const Size(40, 40),
              ),
              icon: const Icon(Ionicons.chevron_back_outline, size: 20),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '账号管理',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ],
      ),
    );
  }

  /// 顶部固定添加入口：短信登录与 Token 导入是同级入口，不再只留一个“+”。
  Widget _buildAddAccountCard(BuildContext context, HomePalette p) {
    return Container(
      key: accountAddCardKey,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(HomeT.radiusCard),
        border: Border.all(color: p.hairline),
        boxShadow: _cardShadow(p),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '添加账号',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '用手机号登录，或粘贴已有 Token',
            style: TextStyle(fontSize: 13, color: p.inkSecondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: accountPhoneAddKey,
                onPressed: () => _openPhoneLogin(context),
                style: FilledButton.styleFrom(
                  backgroundColor: p.markerFill,
                  foregroundColor: p.markerInk,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(HomeT.radiusChip),
                  ),
                ),
                icon: const Icon(Icons.phone_iphone_rounded, size: 18),
                label: const Text('手机号登录'),
              ),
              OutlinedButton.icon(
                key: accountImportButtonKey,
                onPressed: () {
                  WaterHaptics.light();
                  _showImportDialog(context);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.ink,
                  side: BorderSide(color: p.hairline),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(HomeT.radiusChip),
                  ),
                ),
                icon: const Icon(Icons.key_rounded, size: 18),
                label: const Text('导入 Token'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard(BuildContext context, HomePalette p) {
    return Container(
      key: accountEmptyKey,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(HomeT.radiusCard),
        border: Border.all(color: p.hairline),
        boxShadow: _cardShadow(p),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: p.tint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.person_add_alt_1_outlined,
              size: 28,
              color: p.brandInk,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '还没有账号',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '用上方入口添加第一个账号',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }

  void _openPhoneLogin(BuildContext context) {
    WaterHaptics.light();
    final page =
        widget.loginPageBuilder?.call(_handleLoginSuccess) ??
        LoginPage(onLoginSuccess: _handleLoginSuccess);
    waterPush(context, page);
  }

  void _handleLoginSuccess() {
    // 登录页由账号管理压栈打开，成功后回到这里并同步新账号与当前标记。
    // 用 Get.close(1) 直接返回：轻提示是根 Overlay 上的条目而不是路由，
    // 不参与返回栈，这里的返回不会被它拦下。
    Get.close(1);
    _controller.reloadAccounts();
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    Account account,
  ) async {
    final field = TextEditingController(text: account.name);
    final name = await showWaterDialog<String>(
      context: context,
      builder: (dialogContext) {
        final p = HomePalette.of(dialogContext);
        return WaterDialog(
          title: '重命名账号',
          content: TextField(
            key: accountRenameFieldKey,
            controller: field,
            autofocus: true,
            style: TextStyle(color: p.ink),
            decoration: _dialogFieldDecoration(p, hintText: '账号名称'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: waterDialogPrimaryTextStyle(p),
              child: const Text('取消'),
            ),
            FilledButton(
              style: waterDialogFilledStyle(p),
              onPressed: () {
                WaterHaptics.success();
                Navigator.of(dialogContext).pop(field.text.trim());
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    if (name == null || name.isEmpty) return;
    await _controller.rename(account.id, name);
  }

  Future<void> _showDeleteDialog(
    BuildContext context,
    Account account,
  ) async {
    final confirmed = await showWaterDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final p = HomePalette.of(dialogContext);
        return WaterDialog(
          title: '删除账号',
          content: Text(
            '确定删除 ${account.displayName} 吗？此操作不可撤销。',
            style: waterDialogBodyStyle(p),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: waterDialogPrimaryTextStyle(p),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                WaterHaptics.warning();
                Navigator.of(dialogContext).pop(true);
              },
              style: waterDialogDestructiveTextStyle(p),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _controller.remove(account.id);
    }
  }

  Future<void> _recheck(String id) async {
    WaterHaptics.light();
    await _controller.recheck(id);
    final message = _controller.lastRecheckMessage.value;
    if (message.isEmpty) return;
    // 状态没变时（网络错误、限流、账号不存在）只能靠这条提示告诉用户检测
    // 实际执行过以及失败原因。
    WaterNotice.notice(message, duration: const Duration(seconds: 4));
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final field = TextEditingController();
    final submitted = await showWaterDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final p = HomePalette.of(dialogContext);
        return WaterDialog(
          title: '导入 Token',
          content: TextField(
            key: accountImportFieldKey,
            controller: field,
            maxLines: 6,
            autofocus: true,
            style: TextStyle(color: p.ink),
            decoration: _dialogFieldDecoration(
              p,
              hintText: '每行一个 Token，或 手机号#主Token#应用Token',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: waterDialogPrimaryTextStyle(p),
              child: const Text('取消'),
            ),
            FilledButton(
              style: waterDialogFilledStyle(p),
              onPressed: () {
                WaterHaptics.success();
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('导入'),
            ),
          ],
        );
      },
    );
    final raw = field.text.trim();
    if (submitted != true || raw.isEmpty) return;

    await _controller.importTokens(raw);
    final outcome = _controller.lastImport.value;
    if (outcome == null) return;

    if (outcome.savedCount > 0) {
      final notices = outcome.notices.isEmpty
          ? ''
          : '\n${outcome.notices.join('\n')}';
      final errors = outcome.errors.isEmpty
          ? ''
          : '\n部分行未导入：\n${outcome.errors.join('\n')}';
      WaterNotice.success(
        '已导入 ${outcome.savedCount} 个账号$notices$errors',
        duration: Duration(
          seconds: outcome.errors.isEmpty && outcome.notices.isEmpty ? 3 : 8,
        ),
      );
    } else if (outcome.duplicateOnly) {
      // 已存在的 Token 不是无效 Token：不能提示"无效或已过期"。
      WaterNotice.notice(
        '该 Token 已在账号列表中，无需重复导入',
        duration: const Duration(seconds: 4),
      );
    } else {
      WaterNotice.error(
        outcome.errors.isEmpty
            ? 'Token 无效或已过期'
            : outcome.errors.join('\n'),
        duration: const Duration(seconds: 8),
      );
    }
  }
}

class _TokenChannelLine extends StatelessWidget {
  const _TokenChannelLine({
    super.key,
    required this.label,
    required this.token,
    required this.color,
  });

  final String label;
  final String token;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final present = token.trim().isNotEmpty;
    return Row(
      children: [
        Icon(
          present ? Icons.check_circle_rounded : Icons.remove_circle_outline,
          size: 13,
          color: present ? theme.colorScheme.primary : color,
        ),
        const SizedBox(width: 4),
        Text(
          '$label：${present ? maskToken(token) : '未添加'}',
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontFamily: present ? 'monospace' : null,
          ),
        ),
      ],
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.balance,
    required this.isCurrent,
    required this.onSelect,
    required this.onCopy,
    required this.onRename,
    required this.onRecheck,
    required this.onDelete,
  });

  final Account account;
  final AccountBalanceSnapshot? balance;
  final bool isCurrent;
  final VoidCallback onSelect;
  final VoidCallback onCopy;
  final VoidCallback onRename;
  final VoidCallback onRecheck;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = HomePalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor =
        isDark ? theme.colorScheme.primary : _badgeBlueLight;
    final statusColor =
        account.isExpired
            ? (isDark ? _badgeRedDark : _badgeRedLight)
            : accentColor;
    final surface = isCurrent
        ? (isDark
              ? p.selected
              : Color.alphaBlend(
                  HomeT.accentStart.withValues(alpha: 0.08),
                  p.card,
                ))
        : p.card;
    final initial = account.displayName.isEmpty
        ? '?'
        : String.fromCharCode(account.displayName.runes.first);

    return WaterPressable(
      enabled: !isCurrent,
      child: Material(
        key: accountTileKey(account.id),
        color: surface,
        elevation: isCurrent ? 2 : 1,
        surfaceTintColor: Colors.transparent,
        shadowColor: isCurrent
            ? HomeT.accentStart.withValues(alpha: 0.22)
            : p.ink.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HomeT.radiusCard),
          side: BorderSide(
            color: isCurrent ? p.brandInk : p.hairline,
            width: isCurrent ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isCurrent ? null : onSelect,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      key: accountAvatarKey(account.id),
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.tint,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? p.ink : p.brandInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                account.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isCurrent)
                              Container(
                                key: accountCurrentBadgeKey(account.id),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '当前',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: accentColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 8),
                            Container(
                              key: accountStatusKey(account.id),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                account.isExpired ? '已过期' : '有效',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _TokenChannelLine(
                          key: accountMainTokenKey(account.id),
                          label: '主 Token',
                          token: account.token,
                          color: p.inkSecondary,
                        ),
                        const SizedBox(height: 2),
                        _TokenChannelLine(
                          key: accountAppTokenKey(account.id),
                          label: '设备 Token',
                          token: account.appToken,
                          color: p.inkSecondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildBalanceStrip(context, p),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _buildActionButton(
                    key: accountCopyKey(account.id),
                    tooltip: '复制 Token',
                    onPressed: onCopy,
                    icon: Icons.copy_rounded,
                    p: p,
                  ),
                  const SizedBox(width: 8),
                  _buildActionButton(
                    key: accountRenameKey(account.id),
                    tooltip: '重命名',
                    onPressed: onRename,
                    icon: Icons.edit_outlined,
                    p: p,
                  ),
                  const SizedBox(width: 8),
                  _buildActionButton(
                    key: accountRecheckKey(account.id),
                    tooltip: '检测状态',
                    onPressed: onRecheck,
                    icon: Icons.refresh_rounded,
                    p: p,
                  ),
                  const SizedBox(width: 8),
                  _buildActionButton(
                    key: accountDeleteKey(account.id),
                    tooltip: '删除',
                    onPressed: onDelete,
                    icon: Icons.delete_outline_rounded,
                    p: p,
                    destructive: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// 账号卡片的余额与积分条。
  ///
  /// 两列等宽，窄屏大字号下金额用 [FittedBox] 缩小而不是溢出；积分折合
  /// 金额与点数同一行，空间不足时由 [Wrap] 换行。加载中在条尾显示小进度，
  /// 失败或该侧无数据统一显示 `--`。
  Widget _buildBalanceStrip(BuildContext context, HomePalette p) {
    final compact = HomePalette.isCompact(context);
    final wallet = balance?.walletYuan;
    final score = balance?.score;
    final loading = balance?.loading ?? false;
    final labelStyle = TextStyle(
      fontSize: compact ? 10 : 11,
      color: p.inkSecondary,
    );
    final valueStyle = TextStyle(
      fontSize: compact ? 14 : 15,
      fontWeight: FontWeight.w700,
      color: p.ink,
    );
    final moneyStyle = TextStyle(
      fontSize: compact ? 10 : 11,
      color: p.inkSecondary,
    );

    Widget value(String text, {required Key key}) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(key: key, text, maxLines: 1, style: valueStyle),
    );

    Widget animatedValue(
      double number,
      String Function(double) formatter, {
      required Key key,
    }) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: WaterAnimatedNumber(
        value: number,
        formatter: formatter,
        textKey: key,
        maxLines: 1,
        style: valueStyle,
      ),
    );

    Widget metric(String label, Widget content) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: labelStyle,
        ),
        const SizedBox(height: 1),
        content,
      ],
    );

    final scoreMoney = score == null ? null : formatScoreMoney(score);

    return Container(
      key: accountBalanceStripKey(account.id),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 7 : 8,
      ),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusChip),
      ),
      child: Row(
        children: [
          Expanded(
            child: metric(
              '钱包余额',
              wallet == null
                  ? value('--', key: accountWalletBalanceKey(account.id))
                  : animatedValue(
                      wallet,
                      (v) => '¥${v.toStringAsFixed(2)}',
                      key: accountWalletBalanceKey(account.id),
                    ),
            ),
          ),
          Container(
            width: 1,
            height: compact ? 24 : 28,
            margin: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
            color: p.hairline,
          ),
          Expanded(
            child: metric(
              '积分',
              Wrap(
                spacing: 4,
                runSpacing: 0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  score == null
                      ? value(
                          '--',
                          key: accountScoreBalanceKey(account.id),
                        )
                      : animatedValue(
                          score.toDouble(),
                          (v) => _formatScore(v.round()),
                          key: accountScoreBalanceKey(account.id),
                        ),
                  if (scoreMoney != null)
                    Text(scoreMoney, maxLines: 1, style: moneyStyle),
                ],
              ),
            ),
          ),
          if (loading) ...[
            const SizedBox(width: 6),
            WaterSkeleton(
              child: WaterSkeletonBox(
                key: accountBalanceLoadingKey(account.id),
                width: 24,
                height: 8,
                radius: 4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required Key key,
    required String tooltip,
    required VoidCallback onPressed,
    required IconData icon,
    required HomePalette p,
    bool destructive = false,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: p.tint,
        foregroundColor: destructive ? p.destructive : p.inkSecondary,
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      icon: Icon(icon, size: 19),
    );
  }
}
