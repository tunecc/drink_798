import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/wallet.dart';
import '../../core/models/water_usage.dart';
import '../account/account_page.dart';
import 'wallet_controller.dart';

/// 钱包页测试锚点。
const walletPageKey = Key('walletPage');
const walletAccountsKey = Key('walletAccounts');
const walletRetryKey = Key('walletRetry');
const walletProductsRetryKey = Key('walletProductsRetry');
const walletScoreRetryKey = Key('walletScoreRetry');
const walletRechargeKey = Key('walletRecharge');
const walletRechargeConfirmKey = Key('walletRechargeConfirm');
const walletPendingQueryKey = Key('walletPendingQuery');
const walletExchangeQuantityKey = Key('walletExchangeQuantity');
const walletExchangeSubmitKey = Key('walletExchangeSubmit');
const walletExchangeConfirmKey = Key('walletExchangeConfirm');
const walletMessageKey = Key('walletMessage');

Key walletCardKey(String endpointId, String ownerId) =>
    Key('walletCard-$endpointId-$ownerId');
Key walletProductKey(String productId) => Key('walletProduct-$productId');
Key walletExchangeUnitKey(int unit) => Key('walletExchangeUnit-$unit');

/// 钱包与充值页：选择钱包、充值、查询待确认订单，以及积分兑换。
class WalletPage extends StatefulWidget {
  const WalletPage({super.key, this.controller});

  /// 仅供测试注入。
  final WalletController? controller;

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  late final WalletController _controller;
  bool _ownsController = false;
  final TextEditingController _quantityController = TextEditingController(
    text: '1',
  );
  int _unitScore = exchangeTiers.first;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else if (Get.isRegistered<WalletController>()) {
      _controller = Get.find<WalletController>();
    } else {
      _controller = Get.put(WalletController());
      _ownsController = true;
    }
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _quantityController.dispose();
    if (_ownsController) Get.delete<WalletController>();
    super.dispose();
  }

  int get _quantity => int.tryParse(_quantityController.text.trim()) ?? 0;

  int? _totalScore() {
    final available = _controller.availableScore.value;
    if (available == null) return null;
    return exchangeTotalScore(
      unitScore: _unitScore,
      quantity: _quantity,
      available: available,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: walletPageKey,
      appBar: AppBar(
        title: const Text('钱包与充值'),
        actions: [
          Obx(
            () => IconButton(
              tooltip: '刷新',
              onPressed:
                  _controller.isLoading.value ||
                      _controller.busy ||
                      _controller.queryingOrder.value
                  ? null
                  : _controller.load,
              icon: const Icon(Ionicons.refresh_outline),
            ),
          ),
        ],
      ),
      body: Obx(() {
        if (_controller.missingAppToken.value) {
          return _buildMissingAppToken(theme);
        }
        if (_controller.isLoading.value && _controller.wallets.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: _controller.refreshData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (_controller.account != null)
                Text(
                  '当前账号：${_controller.account!.displayName}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 10),
              if (_controller.walletError.value != null)
                _buildError(
                  theme,
                  _controller.walletError.value!,
                  onRetry: _controller.retryBalances,
                  retryKey: walletRetryKey,
                ),
              if (_controller.wallets.isEmpty &&
                  _controller.walletError.value == null &&
                  !_controller.isLoading.value)
                Text(
                  '暂无可充值钱包',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              for (final wallet in _controller.wallets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildWalletCard(theme, wallet),
                ),
              if (_controller.selectedWallet != null) ...[
                const SizedBox(height: 10),
                _buildProducts(theme),
                const SizedBox(height: 12),
                _buildRechargeButton(),
              ],
              if (_controller.pendingOrderId.value != null) ...[
                const SizedBox(height: 14),
                _buildPendingOrder(theme),
              ],
              if (_controller.message.value.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  key: walletMessageKey,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _controller.message.value,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              _buildExchangeSection(theme),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildMissingAppToken(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Ionicons.key_outline,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text('需要用水登录', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '钱包与充值使用设备登录信息。请先在账号管理完成设备登录（应用 Token）。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: walletAccountsKey,
              onPressed: () async {
                await Get.to(() => const AccountPage());
                if (mounted) await _controller.load();
              },
              icon: const Icon(Ionicons.people_outline, size: 18),
              label: const Text('前往账号管理'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(
    ThemeData theme,
    String message, {
    required Future<void> Function() onRetry,
    required Key retryKey,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(
            key: retryKey,
            onPressed: onRetry,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCard(ThemeData theme, WalletAccount wallet) {
    final selected = _controller.selectedWalletKey.value == wallet.identity;
    return Material(
      key: walletCardKey(wallet.endpointId, wallet.ownerId),
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
          : (theme.cardTheme.color ?? theme.colorScheme.surface),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _controller.busy
            ? null
            : () => _controller.selectWallet(wallet.identity),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Ionicons.radio_button_on_outline
                    : Ionicons.radio_button_off_outline,
                size: 20,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  wallet.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                wallet.balanceText,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProducts(ThemeData theme) {
    final error = _controller.productsError.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '充值产品',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (_controller.productsLoading.value)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          )
        else if (error != null)
          _buildError(
            theme,
            error,
            onRetry: _controller.retryProducts,
            retryKey: walletProductsRetryKey,
          )
        else if (_controller.products.isEmpty)
          Text(
            '该钱包暂无充值产品',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final product in _controller.products)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildProductCard(theme, product),
            ),
      ],
    );
  }

  Widget _buildProductCard(ThemeData theme, RechargeProduct product) {
    final selected = _controller.selectedProductId.value == product.id;
    return Material(
      key: walletProductKey(product.id),
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
          : (theme.cardTheme.color ?? theme.colorScheme.surface),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _controller.busy
            ? null
            : () => _controller.selectProduct(product.id),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      product.displayName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        product.priceText,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      if (product.hasDiscount)
                        Text(
                          product.originalPriceText ?? '',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (product.displayDescription != null) ...[
                const SizedBox(height: 4),
                Text(
                  product.displayDescription!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRechargeButton() {
    final enabled =
        _controller.selectedProduct != null &&
        _controller.pendingOrderId.value == null &&
        !_controller.rechargeInProgress.value &&
        !_controller.exchangeInProgress.value;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        key: walletRechargeKey,
        onPressed: enabled ? _confirmRecharge : null,
        icon: _controller.rechargeInProgress.value
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Ionicons.card_outline, size: 18),
        label: const Text('充值'),
      ),
    );
  }

  Future<void> _confirmRecharge() async {
    final wallet = _controller.selectedWallet;
    final product = _controller.selectedProduct;
    if (wallet == null || product == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认充值'),
        content: Text(
          '${product.displayName} · ${product.priceText}\n'
          '充值到「${wallet.name}」',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: walletRechargeConfirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认充值'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.recharge();
  }

  Widget _buildPendingOrder(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '待确认充值订单',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '订单号：${_controller.pendingOrderId.value}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 2),
          Text(
            '如已付款，请勿重复充值；可点击下方按钮查询结果。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: walletPendingQueryKey,
            onPressed: _controller.queryingOrder.value
                ? null
                : _controller.queryPendingOrder,
            icon: _controller.queryingOrder.value
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Ionicons.search_outline, size: 17),
            label: const Text('查询本次充值结果'),
          ),
        ],
      ),
    );
  }

  Widget _buildExchangeSection(ThemeData theme) {
    final busy = _controller.exchangeInProgress.value;
    final available = _controller.availableScore.value;
    final total = _totalScore();
    final canExchange =
        total != null &&
        available != null &&
        _controller.scoreError.value == null &&
        _controller.selectedWallet != null &&
        !busy &&
        !_controller.rechargeInProgress.value;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '积分兑换',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (_controller.scoreLoading.value)
              const Text('可用积分加载中…')
            else if (_controller.scoreError.value != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _controller.scoreError.value!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    key: walletScoreRetryKey,
                    onPressed: _controller.retryBalances,
                    child: const Text('重试'),
                  ),
                ],
              )
            else if (available == null)
              Text(
                '可用积分加载失败',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              )
            else
              Text(
                '可用积分 $available（${formatUsageYuan(available)}）',
                style: theme.textTheme.bodyMedium,
              ),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: [
                for (final unit in exchangeTiers)
                  ButtonSegment<int>(
                    value: unit,
                    label: Text(
                      '$unit 积分',
                      key: walletExchangeUnitKey(unit),
                    ),
                  ),
              ],
              selected: {_unitScore},
              showSelectedIcon: false,
              onSelectionChanged: busy
                  ? null
                  : (selection) {
                      setState(() => _unitScore = selection.first);
                    },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: walletExchangeQuantityKey,
                    controller: _quantityController,
                    enabled: !busy,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: '兑换份数',
                      border: const OutlineInputBorder(),
                      errorText: total == null
                          ? '份数无效或积分不足'
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    total == null
                        ? '合计 --'
                        : '合计 $total 积分\n兑换 ${formatUsageYuan(total)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: walletExchangeSubmitKey,
                onPressed: canExchange ? _confirmExchange : null,
                child: Text(busy ? '兑换进行中…' : '兑换到当前钱包'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '兑换只提交一次；结果不明确时请先核对官方记录，勿重复兑换。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmExchange() async {
    final total = _totalScore();
    final wallet = _controller.selectedWallet;
    if (total == null || wallet == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认兑换'),
        content: Text(
          '合计消耗 $total 积分，兑换 ${formatUsageYuan(total)}，'
          '兑换至「${wallet.name}」。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: walletExchangeConfirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认兑换'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.exchange(unitScore: _unitScore, quantity: _quantity);
    }
  }
}
