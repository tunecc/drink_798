import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import 'usage_history_controller.dart';
import '../settings/water_estimate_settings_sheet.dart';
import '../shared/water_animated_number.dart';
import '../shared/water_motion.dart';
import '../shared/water_skeleton.dart';

/// 页面与列表锚点：widget 测试用这些 key 定位状态与交互元素。
const usageHistoryPageKey = Key('usageHistoryPage');
const usageSkeletonKey = Key('usageHistorySkeleton');
const usageEstimateEntryKey = Key('usageEstimateEntry');
const usageSummaryCardKey = Key('usageSummaryCard');
const usageLoggedOutKey = Key('usageLoggedOut');
const usageDeviceLoginKey = Key('usageDeviceLogin');
const usageEmptyKey = Key('usageEmpty');
const usageRetryKey = Key('usageRetry');
const usageLoadMoreKey = Key('usageLoadMore');
const usageRefreshErrorKey = Key('usageRefreshError');
const usageScoreUnavailableKey = Key('usageScoreUnavailable');

Key usageRecordKey(String billId) => Key('usageRecord-$billId');

/// 用水历史页：汇总卡 + 已加载记录列表 + 分页/刷新。
///
/// 数据全部来自 [UsageHistoryController]；页面只负责呈现状态，不直接发请求。
class UsageHistoryPage extends StatefulWidget {
  const UsageHistoryPage({super.key, this.controller});

  /// 仅供测试注入；生产代码省略，由 GetX 注册/复用。
  final UsageHistoryController? controller;

  @override
  State<UsageHistoryPage> createState() => _UsageHistoryPageState();
}

class _UsageHistoryPageState extends State<UsageHistoryPage> {
  late final UsageHistoryController _controller;
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else if (Get.isRegistered<UsageHistoryController>()) {
      _controller = Get.find<UsageHistoryController>();
    } else {
      _controller = Get.put(UsageHistoryController());
      _ownsController = true;
    }
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    if (_ownsController) {
      Get.delete<UsageHistoryController>();
    }
    super.dispose();
  }

  Future<void> _openEstimateSettings() async {
    WaterHaptics.light();
    final result = await showWaterEstimateSettingsSheet(
      context,
      initial: _controller.estimate.value,
    );
    if (result == null || !mounted) return;
    await _controller.saveEstimate(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      key: usageHistoryPageKey,
      appBar: AppBar(
        title: const Text('用水历史'),
        actions: [
          IconButton(
            key: usageEstimateEntryKey,
            tooltip: '预估水量设置',
            onPressed: _openEstimateSettings,
            icon: const Icon(Ionicons.options_outline),
          ),
          Obx(() {
            final busy =
                _controller.isLoading.value || _controller.isRefreshing.value;
            return IconButton(
              tooltip: '刷新',
              onPressed: busy ? null : _controller.load,
              icon: const Icon(Ionicons.refresh_outline),
            );
          }),
        ],
      ),
      body: Obx(() {
        if (_controller.loggedOut.value) {
          return _buildLoggedOut(theme);
        }
        if (_controller.deviceLoginRequired.value) {
          return _buildDeviceLoginRequired(theme);
        }
        if (_controller.initialError.value != null) {
          return _buildInitialError(theme);
        }
        if (_controller.isLoading.value && _controller.records.isEmpty) {
          return const WaterListSkeleton(
            key: usageSkeletonKey,
            itemCount: 4,
            summaryHeight: 120,
            itemHeight: 88,
          );
        }

        final summary = _controller.summary.value;
        return RefreshIndicator(
          onRefresh: _controller.refreshData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (_controller.refreshError.value != null)
                _buildRefreshError(theme),
              if (summary != null) _buildSummaryCard(context, summary),
              if (_controller.scoreUnavailable.value)
                _buildScoreUnavailable(theme),
              const SizedBox(height: 16),
              if (_controller.records.isEmpty) _buildEmpty(theme),
              if (_controller.records.isNotEmpty) ...[
                Text(
                  '接水记录',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final (index, record) in _controller.records.indexed)
                  WaterStaggeredEntrance(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildRecordTile(theme, record),
                    ),
                  ),
              ],
              _buildLoadMore(theme),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildLoggedOut(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          key: usageLoggedOutKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Ionicons.lock_closed_outline,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text('登录后查看用水历史', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '登录态失效时，请到账号管理重新检测账号',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceLoginRequired(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          key: usageDeviceLoginKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Ionicons.water_outline,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text('完成设备登录后可查看用水记录', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '用水记录使用设备登录信息。请到账号管理完成设备登录（应用 Token）。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialError(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Ionicons.cloud_offline_outline,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            Text(
              _controller.initialError.value!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '这不是“暂无记录”，请稍后重试',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: usageRetryKey,
              onPressed: _controller.load,
              icon: const Icon(Ionicons.refresh_outline, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRefreshError(ThemeData theme) {
    return Container(
      key: usageRefreshErrorKey,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Ionicons.alert_circle_outline,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _controller.refreshError.value!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, WaterUsageSummary summary) {
    final theme = Theme.of(context);
    final estimate = _controller.estimate.value;
    final showWater = estimate.visible;
    final stacked =
        MediaQuery.textScalerOf(context).scale(14) > 17 ||
        MediaQuery.sizeOf(context).width < 340;

    Widget cell(String label, WaterUsageBucket bucket) {
      return Column(
        crossAxisAlignment:
            stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          WaterAnimatedNumber(
            value: bucket.totalMilli.toDouble(),
            formatter: (v) => formatUsageYuan(v.round()),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (showWater) ...[
            const SizedBox(height: 2),
            WaterAnimatedNumber(
              value: bucket.waterMillilitres.toDouble(),
              formatter: (v) => formatEstimatedWater(v.round()),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }

    final cells = [
      cell('今日', summary.today),
      cell('本月', summary.month),
      cell('本年', summary.year),
    ];

    return Card(
      key: usageSummaryCardKey,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stacked)
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                cells[i],
              ]
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: cells[i]),
                  ],
                ],
              ),
            const SizedBox(height: 14),
            Text(
              '仅统计已加载的 ${summary.recordCount} 条记录；'
              '今日/本月/本年按本地日期划分。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              showWater
                  ? '水量为估算值，不区分设备'
                        '（按 ¥${estimate.amountText} ≈ '
                        '${estimate.volumeText} ml 换算）。'
                  : '预估水量已隐藏，可点右上角设置重新开启。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreUnavailable(ThemeData theme) {
    return Container(
      key: usageScoreUnavailableKey,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Ionicons.information_circle_outline,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '积分流水加载失败，费用仅含钱包支付',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return Padding(
      key: usageEmptyKey,
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(
            Ionicons.water_outline,
            size: 44,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 14),
          Text('暂无用水记录', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '完成接水并结算后，记录会出现在这里',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordTile(ThemeData theme, WaterUsageRecord record) {
    final scoreDeducted = record.scorePoints > 0;
    final estimate = _controller.estimate.value;

    return Material(
      key: usageRecordKey(record.billId),
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              record.deviceName,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              formatUsageDateTime(record.occurredAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '总花费 ${formatUsageYuan(record.totalMilli)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (estimate.visible)
                  Text(
                    formatEstimatedWater(record.waterMillilitresFor(estimate)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (scoreDeducted) ...[
              const SizedBox(height: 4),
              Text(
                '钱包 ${formatUsageYuan(record.walletMilli)}'
                ' + 积分抵扣 ${formatUsageYuan(record.scorePoints)}'
                '（${record.scorePoints} 积分）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoadMore(ThemeData theme) {
    if (!_controller.hasMore.value && _controller.loadMoreError.value == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child:
          _controller.isLoadingMore.value
              ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              )
              : Column(
                children: [
                  if (_controller.loadMoreError.value != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _controller.loadMoreError.value!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    key: usageLoadMoreKey,
                    onPressed: _controller.loadMore,
                    icon: const Icon(Ionicons.chevron_down_outline, size: 18),
                    label: Text(
                      _controller.loadMoreError.value == null
                          ? '加载更多'
                          : '重试加载更多',
                    ),
                  ),
                ],
              ),
    );
  }
}
