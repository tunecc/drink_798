import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/score_records.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../../core/theme/water_motion.dart';
import '../account/account_page.dart';
import '../home/home_palette.dart';
import '../shared/water_animated_number.dart';
import '../shared/water_motion.dart';
import '../shared/water_skeleton.dart';
import '../shared/water_ui.dart';
import '../wallet/wallet_page.dart';
import 'score_records_controller.dart';

/// 记录页测试锚点。
const recordsPageKey = Key('scoreRecordsPage');
const recordsSkeletonKey = Key('scoreRecordsSkeleton');
const recordsEmptyKey = Key('scoreRecordsEmpty');
const recordsRetryKey = Key('scoreRecordsRetry');
const recordsRefreshKey = Key('scoreRecordsRefresh');
const recordsWalletKey = Key('scoreRecordsWallet');

Key recordsAccountCardKey(String accountId) =>
    Key('scoreRecordsAccount-$accountId');
Key recordsAccountToggleKey(String accountId) =>
    Key('scoreRecordsAccountToggle-$accountId');
Key recordsScoreTabKey(String accountId) =>
    Key('scoreRecordsScoreTab-$accountId');
Key recordsBillsTabKey(String accountId) =>
    Key('scoreRecordsBillsTab-$accountId');
Key recordsScoreLogKey(String accountId, int index) =>
    Key('scoreRecordsLog-$accountId-$index');
Key recordsBillRowKey(String accountId, String billId) =>
    Key('scoreRecordsBill-$accountId-$billId');
Key recordsAccountRetryKey(String accountId) =>
    Key('scoreRecordsAccountRetry-$accountId');
Key recordsCollapsedScoreKey(String accountId) =>
    Key('scoreRecordsCollapsedScore-$accountId');
Key recordsBillsRetryKey(String accountId) =>
    Key('scoreRecordsBillsRetry-$accountId');
Key recordsLoadMoreKey(String accountId) =>
    Key('scoreRecordsLoadMore-$accountId');
Key recordsPaymentRetryKey(String accountId, String billId) =>
    Key('scoreRecordsPaymentRetry-$accountId-$billId');

/// 积分与消费记录页：按本地账号展示积分明细与接水消费。
class ScoreRecordsPage extends StatefulWidget {
  const ScoreRecordsPage({super.key, this.controller});

  /// 仅供测试注入。
  final ScoreRecordsController? controller;

  @override
  State<ScoreRecordsPage> createState() => _ScoreRecordsPageState();
}

class _ScoreRecordsPageState extends State<ScoreRecordsPage> {
  late final ScoreRecordsController _controller;
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else if (Get.isRegistered<ScoreRecordsController>()) {
      _controller = Get.find<ScoreRecordsController>();
    } else {
      _controller = Get.put(ScoreRecordsController());
      _ownsController = true;
    }
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    if (_ownsController) Get.delete<ScoreRecordsController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    return WaterPageScaffold(
      key: recordsPageKey,
      title: '积分与消费记录',
      actions: [
        IconButton(
          key: recordsWalletKey,
          tooltip: '钱包与充值',
          onPressed: () async {
            WaterHaptics.light();
            await waterPush(context, const WalletPage());
            // 充值/兑换可能改变余额与消费记录，返回后重新加载。
            if (mounted) await _controller.load();
          },
          icon: const Icon(Ionicons.card_outline),
        ),
        Obx(
          () => IconButton(
            key: recordsRefreshKey,
            tooltip: '刷新',
            onPressed: _controller.isLoading.value ? null : _controller.load,
            icon: const Icon(Ionicons.refresh_outline),
          ),
        ),
      ],
      body: Obx(() {
        if (_controller.noAccounts.value) {
          return _buildEmpty(p);
        }
        if (_controller.isLoading.value && _controller.states.isEmpty) {
          return WaterListSkeleton(
            key: recordsSkeletonKey,
            itemCount: 3,
            summaryHeight: 70,
            itemHeight: 104,
          );
        }
        if (_controller.pageError.value != null && _controller.states.isEmpty) {
          return _buildPageError(p);
        }

        final states = _controller.states;
        final ready = states.where((state) => state.overview != null).length;
        final scoreTotal = states.fold<int>(
          0,
          (sum, state) => sum + (state.overview?.validScore ?? 0),
        );

        return RefreshIndicator(
          color: p.brandInk,
          backgroundColor: p.card,
          onRefresh: _controller.refreshData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              WaterStaggeredEntrance(
                index: 0,
                child: WaterCard(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Row(
                    children: [
                      const WaterIconBadge(
                        icon: Ionicons.water_outline,
                        size: 42,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '积分总览',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '已获取 $ready/${states.length} 个账号 · '
                              '可用积分合计 $scoreTotal',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: p.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final (index, state) in states.indexed)
                WaterStaggeredEntrance(
                  index: index + 1,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _AccountRecordsCard(
                      key: recordsAccountCardKey(state.account.id),
                      controller: _controller,
                      state: state,
                    ),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildEmpty(HomePalette p) {
    return WaterStatusView(
      key: recordsEmptyKey,
      icon: Ionicons.people_outline,
      title: '暂无可查询账号',
      message: '先在账号管理中添加账号，再查看积分与消费记录',
      action: FilledButton(
        style: waterFilledButtonStyle(p),
        onPressed: () async {
          WaterHaptics.light();
          await waterPush(context, const AccountPage());
          if (mounted) await _controller.load();
        },
        child: const Text('前往账号管理'),
      ),
    );
  }

  Widget _buildPageError(HomePalette p) {
    return WaterStatusView(
      icon: Ionicons.cloud_offline_outline,
      title: _controller.pageError.value!,
      message: '请检查网络后重试，已加载的数据不会丢失。',
      action: FilledButton.icon(
        key: recordsRetryKey,
        style: waterFilledButtonStyle(p),
        onPressed: _controller.load,
        icon: const Icon(Ionicons.refresh_outline, size: 18),
        label: const Text('重试'),
      ),
    );
  }
}

class _AccountRecordsCard extends StatefulWidget {
  const _AccountRecordsCard({
    super.key,
    required this.controller,
    required this.state,
  });

  final ScoreRecordsController controller;
  final AccountRecordsState state;

  @override
  State<_AccountRecordsCard> createState() => _AccountRecordsCardState();
}

class _AccountRecordsCardState extends State<_AccountRecordsCard> {
  bool _showBills = false;
  bool _collapsed = false;
  final Set<String> _expandedBills = <String>{};

  ScoreRecordsController get _controller => widget.controller;

  AccountRecordsState get _state => widget.state;

  String get _accountId => _state.account.id;

  @override
  void didUpdateWidget(covariant _AccountRecordsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final billIds = widget.state.bills.map((bill) => bill.billId).toSet();
    // 刷新后已不存在的账单不再保留展开状态，避免渲染空展开区。
    _expandedBills.removeWhere((billId) => !billIds.contains(billId));
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final estimate = _controller.estimate.value;

    return WaterCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const WaterIconBadge(icon: Ionicons.water_outline, size: 30),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _state.account.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              if (_collapsed) ...[
                const SizedBox(width: 6),
                _buildCollapsedScore(p),
                const SizedBox(width: 2),
              ],
              if (_state.loggedOut) ...[
                const SizedBox(width: 6),
                _StatusChip(label: '登录失效', color: p.destructive),
              ],
              IconButton(
                key: recordsAccountToggleKey(_accountId),
                tooltip: _collapsed ? '展开账号' : '收起账号',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(foregroundColor: p.inkSecondary),
                onPressed: () {
                  WaterHaptics.selection();
                  setState(() => _collapsed = !_collapsed);
                },
                icon: AnimatedRotation(
                  turns: _collapsed ? 0 : 0.25,
                  duration: WaterMotion.resolve(context, WaterMotion.fast),
                  curve: WaterMotion.standard,
                  child: const Icon(Ionicons.chevron_forward_outline, size: 20),
                ),
              ),
            ],
          ),
          // 收起/展开用同一根高度动画，避免内容瞬间跳变。
          AnimatedSize(
            duration: WaterMotion.resolve(context, WaterMotion.normal),
            curve: WaterMotion.standard,
            alignment: Alignment.topCenter,
            child:
                _collapsed
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildScoreOverview(p),
                          const SizedBox(height: 12),
                          WaterPillTabs<bool>(
                            options: [
                              WaterPillOption<bool>(
                                value: false,
                                label: '积分明细',
                                icon: Ionicons.list_outline,
                                key: recordsScoreTabKey(_accountId),
                              ),
                              WaterPillOption<bool>(
                                value: true,
                                label:
                                    '接水消费${_state.billsLoaded ? ' (${_state.bills.length})' : ''}',
                                icon: Ionicons.water_outline,
                                key: recordsBillsTabKey(_accountId),
                              ),
                            ],
                            selected: _showBills,
                            onChanged: (selection) {
                              setState(() => _showBills = selection);
                            },
                          ),
                          const SizedBox(height: 10),
                          AnimatedSwitcher(
                            duration: WaterMotion.resolve(
                              context,
                              WaterMotion.fast,
                            ),
                            switchInCurve: WaterMotion.enter,
                            switchOutCurve: WaterMotion.exit,
                            child: KeyedSubtree(
                              key: ValueKey<bool>(_showBills),
                              child:
                                  _showBills
                                      ? _buildBills(p, estimate)
                                      : _buildScoreLogs(p),
                            ),
                          ),
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  /// 折叠态在标题行右侧保留当前账号的可用积分，省去展开才能比较的步骤。
  Widget _buildCollapsedScore(HomePalette p) {
    final overview = _state.overview;
    final muted = TextStyle(fontSize: 11.5, color: p.inkSecondary);
    final Widget content;
    if (overview != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text('可用积分', style: muted),
          const SizedBox(width: 5),
          WaterAnimatedNumber(
            value: overview.validScore.toDouble(),
            formatter: (v) => v.round().toString(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.brandInk,
            ),
          ),
        ],
      );
    } else if (_state.overviewLoading) {
      content = Text('积分加载中…', style: muted);
    } else {
      // 失败、未登录或缺少可用登录信息时不能把未知积分显示成 0。
      content = Text('积分不可用', style: muted);
    }
    return ConstrainedBox(
      key: recordsCollapsedScoreKey(_accountId),
      constraints: const BoxConstraints(maxWidth: 140),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: content,
      ),
    );
  }

  Widget _buildScoreOverview(HomePalette p) {
    if (_state.overviewLoading && _state.overview == null) {
      return Row(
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
          Text('积分加载中…', style: TextStyle(fontSize: 12, color: p.inkSecondary)),
        ],
      );
    }
    final overview = _state.overview;
    if (overview == null) {
      return WaterInlineError(
        message: _state.scoreMessage ?? '积分暂不可用',
        retryKey: recordsAccountRetryKey(_accountId),
        onRetry: _controller.load,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: WaterMetric(
            label: '可用积分',
            value: '${overview.validScore}',
            caption: scoreMoneyText(overview.validScore),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: WaterMetric(
            label: '累计积分',
            value: '${overview.totalScore}',
            caption: scoreMoneyText(overview.totalScore),
          ),
        ),
      ],
    );
  }

  Widget _buildScoreLogs(HomePalette p) {
    if (_state.logsLoading && _state.logs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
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
    if (_state.logsFailed) {
      return WaterInlineError(
        message: _state.scoreMessage ?? '积分记录获取失败，请重试',
        retryKey: recordsAccountRetryKey(_accountId),
        onRetry: _controller.load,
      );
    }
    if (_state.logs.isEmpty) {
      return WaterHint(
        text: _state.scoreMessage ?? '暂无积分变动',
        icon: Ionicons.list_outline,
      );
    }

    return Column(
      children: [
        for (
          var index = 0;
          index < _state.logs.length && index < 20;
          index++
        ) ...[
          if (index > 0) Divider(height: 1, color: p.hairline),
          Builder(
            builder: (context) {
              final log = _state.logs[index];
              return Padding(
                key: recordsScoreLogKey(_accountId, index),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    WaterIconBadge(
                      icon:
                          log.isIncome
                              ? Ionicons.add_circle_outline
                              : Ionicons.water_outline,
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: p.ink,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            log.timeText,
                            style: TextStyle(
                              fontSize: 11,
                              color: p.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      log.pointsText,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: log.isIncome ? p.brandInk : p.destructive,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildBills(HomePalette p, WaterEstimate estimate) {
    if (!_state.hasAppToken) {
      return const WaterHint(
        text: '完成设备登录后可查看接水记录',
        icon: Ionicons.key_outline,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildConsumptionStats(p, estimate),
        const SizedBox(height: 10),
        if (_state.billsLoading && _state.bills.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: p.brandInk,
                ),
              ),
            ),
          )
        else if (_state.billsFailed && _state.bills.isEmpty)
          WaterInlineError(
            message: _state.billsMessage ?? '接水记录获取失败，请重试',
            retryKey: recordsBillsRetryKey(_accountId),
            onRetry: _controller.load,
          )
        else if (_state.bills.isEmpty)
          WaterHint(
            text:
                _state.billsLoaded
                    ? (_state.billsMessage ?? '暂无已完成的接水记录')
                    : (_state.billsMessage ?? '接水记录尚未加载'),
          )
        else ...[
          for (var index = 0; index < _state.bills.length; index++) ...[
            if (index > 0) Divider(height: 1, color: p.hairline),
            _buildBillRow(p, estimate, _state.bills[index]),
          ],
          if (_state.hasMore || _state.billsLoading)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child:
                    _state.billsLoading
                        ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: p.brandInk,
                          ),
                        )
                        : OutlinedButton.icon(
                          key: recordsLoadMoreKey(_accountId),
                          style: waterOutlinedButtonStyle(p),
                          onPressed: () => _controller.loadMore(_accountId),
                          icon: const Icon(
                            Ionicons.chevron_down_outline,
                            size: 18,
                          ),
                          label: const Text('加载更多'),
                        ),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            _state.billsMessage ?? '仅统计已加载记录',
            style: TextStyle(fontSize: 11, color: p.inkSecondary),
          ),
        ],
      ],
    );
  }

  Widget _buildConsumptionStats(HomePalette p, WaterEstimate estimate) {
    final summary = _state.consumptionSummary;
    Widget cell(String label, WaterUsageBucket? bucket) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: p.inkSecondary),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  bucket == null ? '--' : formatUsageYuan(bucket.totalMilli),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              if (bucket != null && estimate.visible)
                Text(
                  formatEstimatedWater(bucket.waterMillilitres),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.inkSecondary),
                ),
            ],
          ),
        ),
      );
    }

    final divider = Container(
      width: 1,
      height: 34,
      color: p.hairline.withValues(alpha: 0.65),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: p.tint.withValues(alpha: p.isDark ? 1 : 0.55),
            borderRadius: BorderRadius.circular(HomeT.radiusTile),
          ),
          child: Row(
            children: [
              cell('今日', summary?.today),
              divider,
              cell('本月', summary?.month),
              divider,
              cell('本年', summary?.year),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '仅统计已加载记录，水量为估算值',
          style: TextStyle(fontSize: 11, color: p.inkSecondary),
        ),
      ],
    );
  }

  Widget _buildBillRow(
    HomePalette p,
    WaterEstimate estimate,
    WaterBillEntry bill,
  ) {
    final breakdown = _state.payments[bill.billId];
    final expanded = _expandedBills.contains(bill.billId);
    final loading = _state.paymentLoading.contains(bill.billId);
    final error = _state.paymentErrors[bill.billId];

    return Column(
      key: recordsBillRowKey(_accountId, bill.billId),
      children: [
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(HomeT.radiusTile),
            onTap: () {
              setState(() {
                if (expanded) {
                  _expandedBills.remove(bill.billId);
                } else {
                  _expandedBills.add(bill.billId);
                }
              });
              if (!expanded) {
                unawaited(
                  _controller.loadPaymentDetail(_accountId, bill.billId),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const WaterIconBadge(icon: Ionicons.water_outline, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.deviceName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatShortDateTime(bill.occurredAt),
                          style: TextStyle(fontSize: 11, color: p.inkSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (breakdown != null) ...[
                        Text(
                          breakdown.totalText,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                        if (estimate.visible)
                          Text(
                            estimateWaterText(breakdown.totalMilli, estimate),
                            style: TextStyle(
                              fontSize: 11,
                              color: p.inkSecondary,
                            ),
                          ),
                      ] else
                        Text(
                          error != null ? '金额暂不可用' : '金额加载中…',
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                error != null ? p.destructive : p.inkSecondary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 2),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      expanded
                          ? Ionicons.chevron_up_outline
                          : Ionicons.chevron_down_outline,
                      key: ValueKey<bool>(expanded),
                      size: 16,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child:
              expanded
                  ? Padding(
                    padding: const EdgeInsets.fromLTRB(42, 2, 4, 8),
                    child: _buildPaymentDetail(
                      p,
                      bill,
                      breakdown,
                      loading,
                      error,
                    ),
                  )
                  : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _buildPaymentDetail(
    HomePalette p,
    WaterBillEntry bill,
    PaymentBreakdown? breakdown,
    bool loading,
    String? error,
  ) {
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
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
              '支付明细加载中…',
              style: TextStyle(fontSize: 12, color: p.inkSecondary),
            ),
          ],
        ),
      );
    }
    if (error != null) {
      return WaterInlineError(
        message: error,
        retryKey: recordsPaymentRetryKey(_accountId, bill.billId),
        onRetry: () => _controller.loadPaymentDetail(_accountId, bill.billId),
      );
    }
    if (breakdown == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '金额加载中…',
          style: TextStyle(fontSize: 12, color: p.inkSecondary),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: p.tint.withValues(alpha: p.isDark ? 1 : 0.5),
        borderRadius: BorderRadius.circular(HomeT.radiusChip),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final part in breakdown.parts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child:
                  HomePalette.isCompact(context)
                      // 小屏/大字号时金额行改为上下两行，避免长金额把标签挤没。
                      ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            part.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: p.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            part.value,
                            style: TextStyle(fontSize: 12, color: p.ink),
                          ),
                        ],
                      )
                      : Row(
                        children: [
                          Expanded(
                            child: Text(
                              part.label,
                              style: TextStyle(
                                fontSize: 12,
                                color: p.inkSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              part.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 12, color: p.ink),
                            ),
                          ),
                        ],
                      ),
            ),
          Divider(height: 14, color: p.hairline),
          Row(
            children: [
              Expanded(
                child: Text(
                  '总花费',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  breakdown.totalText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
