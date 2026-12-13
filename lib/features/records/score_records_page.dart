import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/score_records.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../account/account_page.dart';
import '../wallet/wallet_page.dart';
import 'score_records_controller.dart';

/// 记录页测试锚点。
const recordsPageKey = Key('scoreRecordsPage');
const recordsEmptyKey = Key('scoreRecordsEmpty');
const recordsRetryKey = Key('scoreRecordsRetry');
const recordsRefreshKey = Key('scoreRecordsRefresh');
const recordsWalletKey = Key('scoreRecordsWallet');

Key recordsAccountCardKey(String accountId) =>
    Key('scoreRecordsAccount-$accountId');
Key recordsAccountToggleKey(String accountId) =>
    Key('scoreRecordsAccountToggle-$accountId');
Key recordsScoreTabKey(String accountId) => Key('scoreRecordsScoreTab-$accountId');
Key recordsBillsTabKey(String accountId) => Key('scoreRecordsBillsTab-$accountId');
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
    final theme = Theme.of(context);
    return Scaffold(
      key: recordsPageKey,
      appBar: AppBar(
        title: const Text('积分与消费记录'),
        actions: [
          IconButton(
            key: recordsWalletKey,
            tooltip: '钱包与充值',
            onPressed: () async {
              await Get.to(() => const WalletPage());
              // 充值/兑换可能改变余额与消费记录，返回后重新加载。
              if (mounted) await _controller.load();
            },
            icon: const Icon(Ionicons.card_outline),
          ),
          Obx(
            () => IconButton(
              key: recordsRefreshKey,
              tooltip: '刷新',
              onPressed: _controller.isLoading.value
                  ? null
                  : _controller.load,
              icon: const Icon(Ionicons.refresh_outline),
            ),
          ),
        ],
      ),
      body: Obx(() {
        if (_controller.noAccounts.value) {
          return _buildEmpty(theme);
        }
        if (_controller.isLoading.value && _controller.states.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_controller.pageError.value != null &&
            _controller.states.isEmpty) {
          return _buildPageError(theme);
        }

        final states = _controller.states;
        final ready = states.where((state) => state.overview != null).length;
        final scoreTotal = states.fold<int>(
          0,
          (sum, state) => sum + (state.overview?.validScore ?? 0),
        );

        return RefreshIndicator(
          onRefresh: _controller.refreshData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Text(
                '已获取 $ready/${states.length} 个账号 · '
                '可用积分合计 $scoreTotal',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              for (final state in states)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AccountRecordsCard(
                    key: recordsAccountCardKey(state.account.id),
                    controller: _controller,
                    state: state,
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return Center(
      key: recordsEmptyKey,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Ionicons.people_outline,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text('暂无可查询账号', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '先在账号管理中添加账号，再查看积分与消费记录',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                await Get.to(() => const AccountPage());
                if (mounted) await _controller.load();
              },
              child: const Text('前往账号管理'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageError(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _controller.pageError.value!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: recordsRetryKey,
              onPressed: _controller.load,
              icon: const Icon(Ionicons.refresh_outline, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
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
    final theme = Theme.of(context);
    final estimate = _controller.estimate.value;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _state.account.displayName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_collapsed) ...[
                  const SizedBox(width: 8),
                  _buildCollapsedScore(theme),
                  const SizedBox(width: 4),
                ],
                if (_state.loggedOut)
                  _StatusChip(
                    label: '登录失效',
                    color: theme.colorScheme.error,
                  ),
                IconButton(
                  key: recordsAccountToggleKey(_accountId),
                  tooltip: _collapsed ? '展开账号' : '收起账号',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _collapsed = !_collapsed);
                  },
                  icon: Icon(
                    _collapsed
                        ? Ionicons.chevron_forward_outline
                        : Ionicons.chevron_down_outline,
                    size: 20,
                  ),
                ),
              ],
            ),
            if (!_collapsed) ...[
              const SizedBox(height: 8),
              _buildScoreOverview(theme),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text(
                      '积分明细',
                      key: recordsScoreTabKey(_accountId),
                    ),
                    icon: const Icon(Ionicons.list_outline, size: 16),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text(
                      '接水消费${_state.billsLoaded ? ' (${_state.bills.length})' : ''}',
                      key: recordsBillsTabKey(_accountId),
                    ),
                    icon: const Icon(Ionicons.water_outline, size: 16),
                  ),
                ],
                selected: {_showBills},
                showSelectedIcon: false,
                onSelectionChanged: (selection) {
                  setState(() => _showBills = selection.first);
                },
              ),
              const SizedBox(height: 10),
              if (_showBills)
                _buildBills(theme, estimate)
              else
                _buildScoreLogs(theme),
            ],
          ],
        ),
      ),
    );
  }

  /// 折叠态在标题行右侧保留当前账号的可用积分，省去展开才能比较的步骤。
  Widget _buildCollapsedScore(ThemeData theme) {
    final overview = _state.overview;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final Widget content;
    if (overview != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text('可用积分', style: muted),
          const SizedBox(width: 6),
          Text(
            '${overview.validScore}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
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

  Widget _buildScoreOverview(ThemeData theme) {
    if (_state.overviewLoading && _state.overview == null) {
      return Text(
        '积分加载中…',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    final overview = _state.overview;
    if (overview == null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _state.scoreMessage ?? '积分暂不可用',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          TextButton(
            key: recordsAccountRetryKey(_accountId),
            onPressed: _controller.load,
            child: const Text('重试'),
          ),
        ],
      );
    }

    Widget item(String label, int value, String money) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$value',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              money,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        item('可用积分', overview.validScore, scoreMoneyText(overview.validScore)),
        const SizedBox(width: 12),
        item('累计积分', overview.totalScore, scoreMoneyText(overview.totalScore)),
      ],
    );
  }

  Widget _buildScoreLogs(ThemeData theme) {
    if (_state.logsLoading && _state.logs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    if (_state.logsFailed) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _state.scoreMessage ?? '积分记录获取失败，请重试',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          TextButton(
            key: recordsAccountRetryKey(_accountId),
            onPressed: _controller.load,
            child: const Text('重试'),
          ),
        ],
      );
    }
    if (_state.logs.isEmpty) {
      return Text(
        _state.scoreMessage ?? '暂无积分变动',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      children: [
        for (var index = 0;
            index < _state.logs.length && index < 20;
            index++)
          Builder(
            builder: (context) {
              final log = _state.logs[index];
              return Padding(
                key: recordsScoreLogKey(_accountId, index),
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log.title,
                            style: theme.textTheme.bodyMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            log.timeText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      log.pointsText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: log.isIncome
                            ? theme.colorScheme.primary
                            : theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildBills(ThemeData theme, WaterEstimate estimate) {
    if (!_state.hasAppToken) {
      return Text(
        '完成设备登录后可查看接水记录',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildConsumptionStats(theme, estimate),
        const SizedBox(height: 8),
        if (_state.billsLoading && _state.bills.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          )
        else if (_state.billsFailed && _state.bills.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  _state.billsMessage ?? '接水记录获取失败，请重试',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              TextButton(
                key: recordsBillsRetryKey(_accountId),
                onPressed: _controller.load,
                child: const Text('重试'),
              ),
            ],
          )
        else if (_state.bills.isEmpty)
          Text(
            _state.billsLoaded
                ? (_state.billsMessage ?? '暂无已完成的接水记录')
                : (_state.billsMessage ?? '接水记录尚未加载'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else ...[
          for (final bill in _state.bills)
            _buildBillRow(theme, estimate, bill),
          if (_state.hasMore || _state.billsLoading)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Center(
                child: _state.billsLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : OutlinedButton.icon(
                        key: recordsLoadMoreKey(_accountId),
                        onPressed: () => _controller.loadMore(_accountId),
                        icon: const Icon(
                          Ionicons.chevron_down_outline,
                          size: 18,
                        ),
                        label: const Text('加载更多'),
                      ),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            _state.billsMessage ?? '仅统计已加载记录',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConsumptionStats(ThemeData theme, WaterEstimate estimate) {
    final summary = _state.consumptionSummary;
    Widget cell(String label, WaterUsageBucket? bucket) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              bucket == null ? '--' : formatUsageYuan(bucket.totalMilli),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (bucket != null && estimate.visible)
              Text(
                formatEstimatedWater(bucket.waterMillilitres),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            cell('今日', summary?.today),
            cell('本月', summary?.month),
            cell('本年', summary?.year),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '仅统计已加载记录，水量为估算值',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildBillRow(
    ThemeData theme,
    WaterEstimate estimate,
    WaterBillEntry bill,
  ) {
    final breakdown = _state.payments[bill.billId];
    final expanded = _expandedBills.contains(bill.billId);
    final loading = _state.paymentLoading.contains(bill.billId);
    final error = _state.paymentErrors[bill.billId];

    return Padding(
      key: recordsBillRowKey(_accountId, bill.billId),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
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
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.deviceName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          formatShortDateTime(bill.occurredAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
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
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (estimate.visible)
                          Text(
                            estimateWaterText(breakdown.totalMilli, estimate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ] else
                        Text(
                          error != null ? '金额暂不可用' : '金额加载中…',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: error != null
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Ionicons.chevron_up_outline
                        : Ionicons.chevron_down_outline,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              )
            else if (error != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      error,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    key: recordsPaymentRetryKey(_accountId, bill.billId),
                    onPressed: () => _controller.loadPaymentDetail(
                      _accountId,
                      bill.billId,
                    ),
                    child: const Text('重试'),
                  ),
                ],
              )
            else if (breakdown != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final part in breakdown.parts)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                part.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              part.value,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    Divider(color: theme.colorScheme.outlineVariant),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '总花费',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          breakdown.totalText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                child: Text(
                  '金额加载中…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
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
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
