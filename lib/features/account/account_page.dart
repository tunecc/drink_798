import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/models/account.dart';
import '../../core/utils/account_display.dart';
import 'account_controller.dart';

const accountPageKey = Key('accountPage');
const accountImportButtonKey = Key('accountImportButton');
const accountRenameFieldKey = Key('accountRenameField');
const accountImportFieldKey = Key('accountImportField');

Key accountTileKey(String id) => Key('accountTile-$id');
Key accountCopyKey(String id) => Key('accountCopy-$id');
Key accountRenameKey(String id) => Key('accountRename-$id');
Key accountRecheckKey(String id) => Key('accountRecheck-$id');
Key accountDeleteKey(String id) => Key('accountDelete-$id');

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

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
    final theme = Theme.of(context);

    return Scaffold(
      key: accountPageKey,
      appBar: AppBar(
        title: const Text('账号管理'),
        actions: [
          IconButton(
            key: accountImportButtonKey,
            tooltip: '导入 Token',
            onPressed: () => _showImportDialog(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: Obx(() {
        final accounts = _controller.accounts;
        if (accounts.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_off_outlined,
                  size: 40,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Text(
                  '还没有账号',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '点击右上角导入 Token',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: accounts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final account = accounts[index];
            return _AccountTile(
              account: account,
              isCurrent: account.id == _controller.currentAccountId,
              onSelect: () => _controller.select(account.id),
              onCopy: () => _controller.copyToken(account),
              onRename: () => _showRenameDialog(context, account),
              onRecheck: () => _recheck(account.id),
              onDelete: () => _showDeleteDialog(context, account),
            );
          },
        );
      }),
    );
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    Account account,
  ) async {
    final field = TextEditingController(text: account.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('重命名账号'),
        content: TextField(
          key: accountRenameFieldKey,
          controller: field,
          autofocus: true,
          decoration: const InputDecoration(hintText: '账号名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(field.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _controller.rename(account.id, name);
  }

  Future<void> _showDeleteDialog(
    BuildContext context,
    Account account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除账号'),
        content: Text(
          '确定删除 ${account.displayName} 吗？此操作不可撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.remove(account.id);
    }
  }

  Future<void> _recheck(String id) async {
    await _controller.recheck(id);
    final message = _controller.lastRecheckMessage.value;
    if (message.isEmpty) return;
    // 状态没变时（网络错误、限流、账号不存在）只能靠这条提示告诉用户检测
    // 实际执行过以及失败原因。
    Get.snackbar(
      '检测结果',
      message,
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 4),
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final field = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入 Token'),
        content: TextField(
          key: accountImportFieldKey,
          controller: field,
          maxLines: 6,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '每行一个 Token，或 手机号#主Token#应用Token',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    final raw = field.text.trim();
    if (submitted != true || raw.isEmpty) return;

    await _controller.importTokens(raw);
    final outcome = _controller.lastImport.value;
    if (outcome == null) return;

    if (outcome.savedCount > 0) {
      final errors = outcome.errors.isEmpty
          ? ''
          : '\n部分行未导入：\n${outcome.errors.join('\n')}';
      Get.snackbar(
        '成功',
        '已导入 ${outcome.savedCount} 个账号$errors',
        snackPosition: SnackPosition.BOTTOM,
        duration: Duration(seconds: outcome.errors.isEmpty ? 3 : 8),
      );
    } else if (outcome.duplicateOnly) {
      // 已存在的 Token 不是无效 Token：不能提示"无效或已过期"。
      Get.snackbar(
        '提示',
        '该 Token 已在账号列表中，无需重复导入',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
    } else {
      Get.snackbar(
        '导入失败',
        outcome.errors.isEmpty
            ? 'Token 无效或已过期'
            : outcome.errors.join('\n'),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
    }
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.isCurrent,
    required this.onSelect,
    required this.onCopy,
    required this.onRename,
    required this.onRecheck,
    required this.onDelete,
  });

  final Account account;
  final bool isCurrent;
  final VoidCallback onSelect;
  final VoidCallback onCopy;
  final VoidCallback onRename;
  final VoidCallback onRecheck;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor =
        account.isExpired
            ? theme.colorScheme.error
            : theme.colorScheme.primary;

    return Material(
      key: accountTileKey(account.id),
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: isCurrent ? null : onSelect,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      account.displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isCurrent)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '当前',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    account.isExpired ? '已过期' : '有效',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                maskToken(account.token),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    key: accountCopyKey(account.id),
                    tooltip: '复制 Token',
                    onPressed: onCopy,
                    icon: const Icon(Icons.copy_rounded, size: 20),
                  ),
                  IconButton(
                    key: accountRenameKey(account.id),
                    tooltip: '重命名',
                    onPressed: onRename,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    key: accountRecheckKey(account.id),
                    tooltip: '检测状态',
                    onPressed: onRecheck,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                  IconButton(
                    key: accountDeleteKey(account.id),
                    tooltip: '删除',
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
