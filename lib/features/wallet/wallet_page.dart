import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/wallet.dart';
import '../../core/models/water_usage.dart';
import '../account/account_page.dart';
import '../home/home_palette.dart';
import '../shared/water_animated_number.dart';
import '../shared/water_motion.dart';
import '../shared/water_skeleton.dart';
import '../shared/water_ui.dart';
import 'wallet_controller.dart';

/// 钱包页测试锚点。
const walletPageKey = Key('walletPage');
const walletSkeletonKey = Key('walletSkeleton');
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
    final p = HomePalette.of(context);
    return WaterPageScaffold(
      key: walletPageKey,
      title: '钱包与充值',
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
      body: Obx(() {
        if (_controller.missingAppToken.value) {
          return _buildMissingAppToken(p);
        }
        if (_controller.isLoading.value && _controller.wallets.isEmpty) {
          return WaterListSkeleton(
            key: walletSkeletonKey,
            itemCount: 3,
            summaryHeight: 78,
            itemHeight: 66,
          );
        }
        return RefreshIndicator(
          color: p.brandInk,
          backgroundColor: p.card,
          onRefresh: _controller.refreshData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              if (_controller.account != null) ...[
                WaterStaggeredEntrance(index: 0, child: _buildAccountSummary(p)),
                const SizedBox(height: 12),
              ],
              WaterStaggeredEntrance(index: 1, child: _buildWallets(p)),
              if (_controller.selectedWallet != null) ...[
                const SizedBox(height: 14),
                WaterStaggeredEntrance(index: 2, child: _buildRechargeSection(p)),
              ],
              if (_controller.pendingOrderId.value != null) ...[
                const SizedBox(height: 14),
                WaterStaggeredEntrance(index: 3, child: _buildPendingOrder(p)),
              ],
              if (_controller.message.value.isNotEmpty) ...[
                const SizedBox(height: 14),
                WaterStaggeredEntrance(index: 4, child: _buildMessage(p)),
              ],
              const SizedBox(height: 16),
              WaterStaggeredEntrance(index: 5, child: _buildExchangeSection(p)),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildMissingAppToken(HomePalette p) {
    return WaterStatusView(
      icon: Ionicons.key_outline,
      title: '需要用水登录',
      message: '钱包与充值使用设备登录信息。请先在账号管理完成设备登录（应用 Token）。',
      action: FilledButton.icon(
        key: walletAccountsKey,
        style: waterFilledButtonStyle(p),
        onPressed: () async {
          WaterHaptics.light();
          await waterPush(context, const AccountPage());
          if (mounted) await _controller.load();
        },
        icon: const Icon(Ionicons.people_outline, size: 18),
        label: const Text('前往账号管理'),
      ),
    );
  }

  /// 顶部摘要：当前账号 + 选中钱包的可用余额。
  Widget _buildAccountSummary(HomePalette p) {
    final account = _controller.account!;
    final wallet = _controller.selectedWallet;
    return WaterCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        children: [
          const WaterIconBadge(icon: Ionicons.person_outline, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前账号',
                  style: TextStyle(fontSize: 11.5, color: p.inkSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  account.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                if (wallet != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    '可用余额 ${wallet.balanceText} · '
                    '${_controller.wallets.length} 个钱包',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.brandInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWallets(HomePalette p) {
    final error = _controller.walletError.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WaterSectionHeader(
          title: '我的钱包',
          trailing:
              _controller.wallets.isEmpty
                  ? null
                  : Text(
                    '${_controller.wallets.length} 个',
                    style: TextStyle(fontSize: 11.5, color: p.inkSecondary),
                  ),
        ),
        const SizedBox(height: 8),
        if (error != null) ...[
          WaterInlineError(
            message: error,
            retryKey: walletRetryKey,
            onRetry: _controller.retryBalances,
          ),
          const SizedBox(height: 8),
        ],
        if (_controller.wallets.isEmpty &&
            error == null &&
            !_controller.isLoading.value)
          const WaterHint(text: '暂无可充值钱包', icon: Ionicons.card_outline)
        else
          for (final wallet in _controller.wallets)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildWalletCard(p, wallet),
            ),
      ],
    );
  }

  Widget _buildWalletCard(HomePalette p, WalletAccount wallet) {
    final selected = _controller.selectedWalletKey.value == wallet.identity;
    return WaterCard(
      key: walletCardKey(wallet.endpointId, wallet.ownerId),
      selected: selected,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap:
          _controller.busy
              ? null
              : () {
                  WaterHaptics.selection();
                  _controller.selectWallet(wallet.identity);
                },
      child: Row(
        children: [
          WaterSelectionMark(selected: selected),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wallet.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(height: 2),
                  Text(
                    '充值目标钱包',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.brandInk,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '余额',
                style: TextStyle(fontSize: 10.5, color: p.inkSecondary),
              ),
              WaterAnimatedNumber(
                value: wallet.balance,
                formatter: (v) => formatUsageYuan((v * 1000).round()),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRechargeSection(HomePalette p) {
    final selectedProduct = _controller.selectedProduct;
    return WaterCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WaterSectionHeader(title: '充值产品'),
          const SizedBox(height: 3),
          Text(
            '选择面额后确认充值，支付结果会自动核对。',
            style: TextStyle(fontSize: 11.5, color: p.inkSecondary),
          ),
          const SizedBox(height: 12),
          _buildProducts(p),
          if (selectedProduct != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
                borderRadius: BorderRadius.circular(HomeT.radiusChip),
              ),
              child: Row(
                children: [
                  Icon(Ionicons.checkmark_circle, size: 16, color: p.brandInk),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '已选 ${selectedProduct.displayName} · '
                      '${selectedProduct.priceText}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildRechargeButton(p),
        ],
      ),
    );
  }

  Widget _buildProducts(HomePalette p) {
    final error = _controller.productsError.value;
    if (_controller.productsLoading.value) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: p.brandInk,
            ),
          ),
        ),
      );
    }
    if (error != null) {
      return WaterInlineError(
        message: error,
        retryKey: walletProductsRetryKey,
        onRetry: _controller.retryProducts,
      );
    }
    if (_controller.products.isEmpty) {
      return const WaterHint(text: '该钱包暂无充值产品', icon: Ionicons.card_outline);
    }

    final compact = HomePalette.isCompact(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final tileWidth =
            compact ? constraints.maxWidth : (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final product in _controller.products)
              SizedBox(width: tileWidth, child: _buildProductCard(p, product)),
          ],
        );
      },
    );
  }

  Widget _buildProductCard(HomePalette p, RechargeProduct product) {
    final selected = _controller.selectedProductId.value == product.id;
    return WaterCard(
      key: walletProductKey(product.id),
      selected: selected,
      elevated: false,
      radius: HomeT.radiusTile,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      onTap:
          _controller.busy
              ? null
              : () {
                  WaterHaptics.selection();
                  _controller.selectProduct(product.id);
                },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  product.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              WaterSelectionMark(selected: selected, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              product.priceText,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.brandInk,
              ),
            ),
          ),
          if (product.hasDiscount)
            Text(
              product.originalPriceText ?? '',
              style: TextStyle(
                fontSize: 11,
                color: p.inkSecondary,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          if (product.displayDescription != null) ...[
            const SizedBox(height: 4),
            Text(
              product.displayDescription!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: p.inkSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRechargeButton(HomePalette p) {
    final enabled =
        _controller.selectedProduct != null &&
        _controller.pendingOrderId.value == null &&
        !_controller.rechargeInProgress.value &&
        !_controller.exchangeInProgress.value;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        key: walletRechargeKey,
        style: waterFilledButtonStyle(p),
        onPressed: enabled ? _confirmRecharge : null,
        icon:
            _controller.rechargeInProgress.value
                ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                : const Icon(Ionicons.card_outline, size: 18),
        label: Text(_controller.rechargeInProgress.value ? '充值处理中…' : '充值'),
      ),
    );
  }

  Future<void> _confirmRecharge() async {
    WaterHaptics.medium();
    final wallet = _controller.selectedWallet;
    final product = _controller.selectedProduct;
    if (wallet == null || product == null) return;
    final p = HomePalette.of(context);
    final confirmed = await showWaterSheet<bool>(
      context: context,
      title: '确认充值',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WaterDetailRow(label: '充值产品', value: product.displayName),
          WaterDetailRow(
            label: '支付金额',
            value: product.priceText,
            emphasized: true,
          ),
          WaterDetailRow(label: '到账钱包', value: wallet.name),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
            ),
            child: Text(
              '确认后将创建充值订单并拉起支付宝；如已付款，请勿重复充值。',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: p.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: waterOutlinedButtonStyle(p, vertical: 13),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: walletRechargeConfirmKey,
                  style: waterFilledButtonStyle(p, vertical: 13),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认充值'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.recharge();
  }

  Widget _buildPendingOrder(HomePalette p) {
    return WaterCard(
      padding: const EdgeInsets.all(14),
      color: p.tint.withValues(alpha: p.isDark ? 1 : 0.62),
      elevated: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const WaterIconBadge(icon: Ionicons.receipt_outline, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '待确认充值订单',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '订单号：${_controller.pendingOrderId.value}',
            style: TextStyle(fontSize: 12, color: p.ink),
          ),
          const SizedBox(height: 2),
          Text(
            '如已付款，请勿重复充值；可点击下方按钮查询结果。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: p.inkSecondary,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: walletPendingQueryKey,
            style: waterOutlinedButtonStyle(p, vertical: 10),
            onPressed:
                _controller.queryingOrder.value
                    ? null
                    : _controller.queryPendingOrder,
            icon:
                _controller.queryingOrder.value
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

  Widget _buildMessage(HomePalette p) {
    return WaterCard(
      key: walletMessageKey,
      padding: const EdgeInsets.all(12),
      color: p.tint.withValues(alpha: p.isDark ? 1 : 0.62),
      elevated: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Ionicons.information_circle_outline,
            size: 18,
            color: p.brandInk,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _controller.message.value,
              style: TextStyle(fontSize: 12, height: 1.4, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExchangeSection(HomePalette p) {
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

    return WaterCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WaterSectionHeader(
            title: '积分兑换',
            trailing: Text(
              '每次 ${exchangeTiers.map((unit) => '$unit').join(' / ')} 积分',
              style: TextStyle(fontSize: 10.5, color: p.inkSecondary),
            ),
          ),
          const SizedBox(height: 10),
          if (_controller.scoreLoading.value)
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: p.brandInk,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '可用积分加载中…',
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                ),
              ],
            )
          else if (_controller.scoreError.value != null)
            WaterInlineError(
              message: _controller.scoreError.value!,
              retryKey: walletScoreRetryKey,
              onRetry: _controller.retryBalances,
            )
          else if (available == null)
            Text(
              '可用积分加载失败',
              style: TextStyle(fontSize: 12, color: p.destructive),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
                borderRadius: BorderRadius.circular(HomeT.radiusChip),
              ),
              child: Row(
                children: [
                  Icon(Ionicons.flash_outline, size: 16, color: p.brandInk),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '可用积分 $available（${formatUsageYuan(available)}）',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          WaterPillTabs<int>(
            options: [
              for (final unit in exchangeTiers)
                WaterPillOption<int>(
                  value: unit,
                  label: '$unit 积分',
                  key: walletExchangeUnitKey(unit),
                ),
            ],
            selected: _unitScore,
            onChanged:
                busy
                    ? null
                    : (selection) {
                      setState(() => _unitScore = selection);
                    },
          ),
          const SizedBox(height: 12),
          TextField(
            key: walletExchangeQuantityKey,
            controller: _quantityController,
            enabled: !busy,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            style: TextStyle(fontSize: 14, color: p.ink),
            decoration: InputDecoration(
              labelText: '兑换份数',
              hintText: '输入兑换份数',
              labelStyle: TextStyle(color: p.inkSecondary),
              floatingLabelStyle: TextStyle(color: p.brandInk),
              filled: true,
              fillColor: p.isDark ? p.selected : p.tint.withValues(alpha: 0.45),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(HomeT.radiusTile),
                borderSide: BorderSide(color: p.hairline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(HomeT.radiusTile),
                borderSide: BorderSide(color: p.hairline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(HomeT.radiusTile),
                borderSide: BorderSide(color: p.brandInk, width: 1.6),
              ),
              errorText: total == null ? '份数无效或积分不足' : null,
              errorStyle: TextStyle(fontSize: 11, color: p.destructive),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
            ),
            child: Row(
              children: [
                Text(
                  '合计',
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    total == null
                        ? '--'
                        : '$total 积分 · ${formatUsageYuan(total)}',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: walletExchangeSubmitKey,
              style: waterFilledButtonStyle(p),
              onPressed: canExchange ? _confirmExchange : null,
              child: Text(busy ? '兑换进行中…' : '兑换到当前钱包'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '兑换只提交一次；结果不明确时请先核对官方记录，勿重复兑换。',
            style: TextStyle(fontSize: 11, height: 1.4, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmExchange() async {
    final total = _totalScore();
    final wallet = _controller.selectedWallet;
    if (total == null || wallet == null) return;
    final p = HomePalette.of(context);
    final confirmed = await showWaterSheet<bool>(
      context: context,
      title: '确认兑换',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WaterDetailRow(label: '兑换档位', value: '$_unitScore 积分 × $_quantity 份'),
          WaterDetailRow(label: '消耗积分', value: '$total 积分'),
          WaterDetailRow(
            label: '兑换金额',
            value: formatUsageYuan(total),
            emphasized: true,
          ),
          WaterDetailRow(label: '到账钱包', value: wallet.name),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
            ),
            child: Text(
              '兑换只提交一次；结果不明确时请先核对官方记录，勿重复兑换。',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: p.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: waterOutlinedButtonStyle(p, vertical: 13),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: walletExchangeConfirmKey,
                  style: waterFilledButtonStyle(p, vertical: 13),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认兑换'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.exchange(unitScore: _unitScore, quantity: _quantity);
    }
  }
}
