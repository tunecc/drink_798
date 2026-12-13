import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:ionicons/ionicons.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/models/device_model.dart';
import '../../core/models/water_estimate.dart';
import '../../core/models/water_usage.dart';
import '../../core/services/diagnostic_log.dart';
import '../../core/utils/score_money.dart';
import '../account/account_page.dart';
import '../records/score_records_page.dart';
import '../usage/usage_history_page.dart';
import '../wallet/wallet_page.dart';
import 'device_detail_sheet.dart';
import 'device_failure_dialog.dart';
import 'home_controller.dart';
import 'home_palette.dart';
import 'home_prompt_colors.dart';
import 'water_refresh_indicator.dart';

/// 页面结构锚点。widget 测试靠这些 key 取"实际绘制的表面与文字颜色"，
/// 所以改名或删掉会直接让验收断言失效，不是可选装饰。
const homeBackgroundKey = Key('homeBackground');
const statusPillKey = Key('statusPill');
const statusPillIconKey = Key('statusPillIcon');
const statusProgressKey = Key('statusProgress');
const accountEntryKey = Key('accountEntry');
const accountExpiredMarkerKey = Key('accountExpiredMarker');
const balanceSectionKey = Key('balanceSection');
const homeScoreEntryKey = Key('homeScoreEntry');
const usageHistoryCardKey = Key('usageHistoryCard');
const primaryActionKey = Key('primaryAction');
const layoutToggleKey = Key('layoutToggle');
const reorderToggleKey = Key('reorderToggle');
const deviceManageSheetKey = Key('deviceManageSheet');
const settingsSheetKey = Key('settingsSheet');
const settingsAccountsKey = Key('settingsAccounts');
const settingsRecordsKey = Key('settingsRecords');
const settingsWalletKey = Key('settingsWallet');
const settingsDiagnosticsKey = Key('settingsDiagnostics');
const settingsAboutKey = Key('settingsAbout');
const aboutAppIconKey = Key('aboutAppIcon');
const emptyScanActionKey = Key('emptyScanAction');

/// 顶部状态胶囊与账号头像共用的视觉高度，两者必须保持等高对齐。
const _topControlHeight = 40.0;

Key deviceTileKey(String id) => Key('deviceTile-$id');

/// 设备项右侧的备注编辑按钮容器：命中区基线就钉在这个 key 上。
Key deviceEditKey(String id) => Key('deviceEdit-$id');

/// 设备项右侧的详情入口容器。与编辑按钮分开，避免两个动作互相顶掉。
Key deviceDetailKey(String id) => Key('deviceDetail-$id');

/// 选中角标的底色容器。角标是选中态的第二语言，测试要能单独取到它的面，
/// 而 find.ancestor 在一串同类型容器里给不出"最内层"的稳定顺序。
Key deviceCheckMarkerKey(String id) => Key('deviceCheckMarker-$id');

/// 排序模式提示条自己的面：规格要求它和平常浏览分开。
const reorderHintKey = Key('reorderHint');

/// 抽屉顶部的拖拽条。两个抽屉各开各的，同一时刻只会有一个在树上。
const sheetGrabberKey = Key('sheetGrabber');

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    // build 可能被反复调用，控制器只在首次注册时创建；
    // 测试先注入替身再泵页面，这里的分支保证它不被真实单例顶掉。
    final controller = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : Get.put(HomeController());

    return Scaffold(
      // 本体色由页面自己给定，不用全局 scaffoldBackgroundColor：
      // 加载态、overscroll 发光和抽屉底衬都跟着走，才不会露出第二层灰。
      backgroundColor: HomePalette.of(context).page,
      body: Stack(
        children: [
          // 背景渐变：空闲=品牌锚点，接水中=水色渐变；两者都以本体色收尾。
          Positioned.fill(
            child: Obx(() => AnimatedContainer(
              key: homeBackgroundKey,
              duration: const Duration(milliseconds: 800),
              decoration: BoxDecoration(
                gradient: HomePalette.of(context).idleBackground,
              ),
              foregroundDecoration: controller.isDrinking.value
                  ? BoxDecoration(
                      gradient: HomePalette.of(context).activeBackground,
                    )
                  : null,
            )),
          ),

          // 气泡动画
          Obx(() => controller.isDrinking.value
              ? const _BubbleAnimation()
              : const SizedBox.shrink()),

          // 主要内容
          SafeArea(
            child: Column(
              children: [
                _buildAppBar(context, controller),
                Expanded(
                  child: Obx(() {
                    if (controller.isLoading.value) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final content = _buildContent(context, controller);
                    if (controller.isReordering.value) {
                      return content;
                    }
                    return WaterRefreshIndicator(
                      key: homeRefreshIndicatorKey,
                      onRefresh: controller.refreshHome,
                      child: content,
                    );
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 顶部导航栏：状态胶囊、账号入口和设置；刷新由内容区下拉手势承担。
  Widget _buildAppBar(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);
    final compact = HomePalette.isCompact(context);

    return Obx(() {
      final isDrinking = controller.isDrinking.value;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 16 : 20,
          compact ? 6 : 10,
          compact ? 8 : 12,
          0,
        ),
        child: Column(
          children: [
            Row(
              children: [
                _buildStatusPill(context, p, isDrinking, compact),
                const Spacer(),
                _buildAccountEntry(context, controller, p),
                IconButton(
                  onPressed: () => _showSettingsSheet(context, controller),
                  icon: Icon(
                    Ionicons.settings_outline,
                    color: p.neutralGlyph,
                  ),
                  tooltip: '设置',
                ),
              ],
            ),
            if (isDrinking)
              Padding(
                padding: EdgeInsets.only(top: compact ? 4 : 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    key: statusProgressKey,
                    minHeight: 2,
                    backgroundColor: p.hairline.withValues(alpha: 0.35),
                    valueColor: AlwaysStoppedAnimation<Color>(p.brandInk),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }

  Widget _buildStatusPill(
    BuildContext context,
    HomePalette p,
    bool isDrinking,
    bool compact,
  ) {
    return AnimatedContainer(
      key: statusPillKey,
      duration: const Duration(milliseconds: 300),
      height: _topControlHeight,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
      decoration: BoxDecoration(
        gradient: isDrinking ? p.accentFill : null,
        color: isDrinking ? null : p.card,
        borderRadius: BorderRadius.circular(999),
        border: isDrinking ? null : Border.all(color: p.hairline, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isDrinking ? Ionicons.water : Ionicons.water_outline,
            key: statusPillIconKey,
            size: compact ? 16 : 18,
            color: isDrinking ? Colors.white : p.brandInk,
          ),
          const SizedBox(width: 6),
          Text(
            isDrinking ? '正在接水中' : '准备就绪',
            style: TextStyle(
              fontSize: compact ? 14 : 15,
              fontWeight: FontWeight.w700,
              color: isDrinking ? Colors.white : p.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountEntry(
    BuildContext context,
    HomeController controller,
    HomePalette p,
  ) {
    final account = controller.currentAccount;
    final name = account?.displayName.trim() ?? '';
    final initial = name.isEmpty ? null : String.fromCharCode(name.runes.first);

    return Tooltip(
      message: '账号管理',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          key: accountEntryKey,
          customBorder: const CircleBorder(),
          onTap: () => Get.to(() => const AccountPage()),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: _topControlHeight,
                height: _topControlHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.hairline, width: 1),
                ),
                child: initial == null
                    ? Icon(
                        Ionicons.person_outline,
                        size: 20,
                        color: p.brandInk,
                      )
                    : Text(
                        initial,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: p.brandInk,
                        ),
                      ),
              ),
              if (account?.isExpired ?? false)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    key: accountExpiredMarkerKey,
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: p.destructive,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.card, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 主要内容
  Widget _buildContent(BuildContext context, HomeController controller) {
    final compact = HomePalette.isCompact(context);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: compact ? 6 : 10),

          // 余额条（登录后展示；未知值以占位符呈现）
          _buildBalanceStrip(context, controller),

          // 今日用水入口（登录后展示，失败时以占位符呈现）
          _buildUsageCard(context, controller),

          // 设备选择区域
          _buildDeviceSection(context, controller),

          SizedBox(height: compact ? 12 : 20),

          // 操作按钮
          _buildActionButton(context, controller),

          SizedBox(height: compact ? 10 : 20),

          // 底部功能按钮
          _buildBottomActions(context, controller),

          SizedBox(height: compact ? 10 : 20),
        ],
      ),
    );
  }

  /// 余额条：钱包余额 + 积分，登录后展示。
  ///
  /// 高度压到一行的量级；积分金额与点数同一行，窄宽时由 Wrap 换行。
  /// 未知值以 `--` 占位，不做可交互元素。
  Widget _buildBalanceStrip(BuildContext context, HomeController controller) {
    return Obx(() {
      if (!controller.balanceVisible.value) return const SizedBox.shrink();
      final p = HomePalette.of(context);
      final compact = HomePalette.isCompact(context);
      final wallet = controller.walletBalance.value;
      final score = controller.scoreBalance.value;
      final labelSize = compact ? 10.0 : 11.0;
      final valueSize = compact ? 15.0 : 17.0;

      Widget cell(
        String label,
        Widget value, {
        Key? key,
        VoidCallback? onTap,
      }) {
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: labelSize, color: p.inkSecondary),
            ),
            const SizedBox(height: 1),
            value,
          ],
        );
        return Expanded(
          child: onTap == null
              ? content
              : Material(
                  key: key,
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(8),
                    child: content,
                  ),
                ),
        );
      }

      Widget number(String text) => Text(
        text,
        style: TextStyle(
          fontSize: valueSize,
          fontWeight: FontWeight.bold,
          color: p.ink,
        ),
      );

      final scoreText = score == null ? '--' : '$score';
      final scoreMoney = score == null ? null : formatScoreMoney(score);

      final strip = Container(
        key: balanceSectionKey,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: compact ? 8 : 10,
        ),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.hairline, width: 1),
        ),
        child: Row(
          children: [
            cell(
              '钱包余额',
              number(wallet == null ? '--' : '¥${wallet.toStringAsFixed(2)}'),
            ),
            Container(
              width: 1,
              height: compact ? 22 : 26,
              margin: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
              color: p.hairline,
            ),
            cell(
              '积分',
              Wrap(
                spacing: 6,
                runSpacing: 0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  number(scoreText),
                  if (scoreMoney != null)
                    Text(
                      scoreMoney,
                      style: TextStyle(
                        fontSize: labelSize,
                        color: p.inkSecondary,
                      ),
                    ),
                ],
              ),
              key: homeScoreEntryKey,
              onTap: () async {
                await Get.to(() => const ScoreRecordsPage());
                unawaited(controller.refreshBalances());
                unawaited(controller.refreshUsageSummary());
              },
            ),
          ],
        ),
      );
      // 间距跟条一起出现，避免未登录时设备区上方多出一段空隙。
      return Column(
        children: [
          strip,
          SizedBox(height: compact ? 10 : 14),
        ],
      );
    });
  }

  /// 今日用水卡：今日花费 + 估算水量，点击进入完整历史页。
  ///
  /// 登录后展示入口；数据未加载成功时以 `--` 占位，避免把“没加载到”
  /// 误报成“今日 0 元”。
  Widget _buildUsageCard(BuildContext context, HomeController controller) {
    return Obx(() {
      if (!controller.usageSummaryVisible.value) {
        return const SizedBox.shrink();
      }
      // 排序模式把高度让给拖拽列表：提示条是固定高度，小屏 + 大字号下
      // 再放用水卡会把设备区挤到溢出，退出排序后卡片自动回来。
      if (controller.isReordering.value) {
        return const SizedBox.shrink();
      }
      final summary = controller.usageSummary.value;
      final p = HomePalette.of(context);
      final compact = HomePalette.isCompact(context);
      final today = summary?.today;
      final showWater = controller.waterEstimate.value.visible;

      Future<void> openHistory() async {
        await Get.to(() => const UsageHistoryPage());
        unawaited(controller.refreshUsageSummary());
      }

      // 紧凑布局下整卡压成一行：小屏 + 大字号时，完整卡片会把固定内容
      // 顶出 Column（RenderFlex overflow），单行仍保留入口与两个数值。
      if (compact) {
        return Column(
          children: [
            Material(
              key: usageHistoryCardKey,
              color: p.card,
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
              child: InkWell(
                borderRadius: BorderRadius.circular(HomeT.radiusChip),
                onTap: openHistory,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(HomeT.radiusChip),
                    border: Border.all(color: p.hairline, width: 1),
                  ),
                  child: Row(
                    children: [
                      Icon(Ionicons.water_outline, size: 17, color: p.brandInk),
                      const SizedBox(width: 7),
                      Text(
                        '今日用水',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          today == null
                              ? (showWater ? '-- · 估算 --' : '--')
                              : showWater
                              ? '${formatUsageYuan(today.totalMilli)} · '
                                    '${formatEstimatedWater(today.waterMillilitres)}'
                              : formatUsageYuan(today.totalMilli),
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Ionicons.chevron_forward_outline,
                        size: 14,
                        color: p.neutralGlyph,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
        );
      }

      return Column(
        children: [
          Material(
            key: usageHistoryCardKey,
            color: p.card,
            borderRadius: BorderRadius.circular(HomeT.radiusCard),
            child: InkWell(
              borderRadius: BorderRadius.circular(HomeT.radiusCard),
              onTap: openHistory,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 14 : 18,
                  vertical: compact ? 10 : 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(HomeT.radiusCard),
                  border: Border.all(color: p.hairline, width: 1),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Ionicons.water_outline,
                        size: 22,
                        color: p.brandInk,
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
                                  '今日用水',
                                  style: TextStyle(
                                    fontSize: compact ? 13 : 14,
                                    fontWeight: FontWeight.w700,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                              Icon(
                                Ionicons.chevron_forward_outline,
                                size: 16,
                                color: p.neutralGlyph,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 12,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                today == null
                                    ? '--'
                                    : formatUsageYuan(today.totalMilli),
                                style: TextStyle(
                                  fontSize: compact ? 18 : 21,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              if (showWater)
                                Text(
                                  today == null
                                      ? '估算 --'
                                      : '估算 ${formatEstimatedWater(today.waterMillilitres)}',
                                  style: TextStyle(
                                    fontSize: compact ? 11 : 12,
                                    color: p.inkSecondary,
                                  ),
                                ),
                            ],
                          ),
                          if (controller.usageScoreUnavailable.value) ...[
                            const SizedBox(height: 2),
                            Text(
                              '积分流水不可用，费用仅含钱包支付',
                              style: TextStyle(
                                fontSize: compact ? 10 : 11,
                                color: p.inkSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 10 : 14),
        ],
      );
    });
  }

  /// 设备选择区域
  Widget _buildDeviceSection(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);

    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '我的设备',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              Obx(() {
                final isGrid = controller.layoutMode.value == 'grid';
                return IconButton(
                  key: layoutToggleKey,
                  tooltip: isGrid ? '单列布局' : '双列布局',
                  onPressed: controller.isReordering.value
                      ? null
                      : () => controller.setLayoutMode(isGrid ? 'list' : 'grid'),
                  icon: Icon(
                    isGrid ? Ionicons.list_outline : Ionicons.grid_outline,
                    size: 20,
                    color: p.neutralGlyph,
                  ),
                );
              }),
              Obx(() {
                final reordering = controller.isReordering.value;
                return IconButton(
                  key: reorderToggleKey,
                  tooltip: reordering ? '完成排序' : '调整顺序',
                  onPressed: controller.toggleReorderMode,
                  icon: Icon(
                    reordering
                        ? Ionicons.checkmark
                        : Ionicons.swap_vertical_outline,
                    size: 20,
                    color: reordering ? p.brandInk : p.neutralGlyph,
                  ),
                );
              }),
              TextButton.icon(
                onPressed: controller.scanAndAddDevice,
                style: TextButton.styleFrom(foregroundColor: p.brandInk),
                icon: const Icon(Ionicons.add_circle_outline, size: 20),
                label: const Text('添加'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Obx(() {
              if (controller.deviceList.isEmpty) {
                return _buildEmptyDeviceCard(context, controller);
              }
              if (controller.isReordering.value) {
                return _buildReorderList(context, controller);
              }
              if (controller.layoutMode.value == 'grid') {
                return _buildDeviceGridLayout(context, controller);
              }
              return _buildDeviceCompactList(context, controller);
            }),
          ),
        ],
      ),
    );
  }

  /// 空设备卡片
  Widget _buildEmptyDeviceCard(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);
    final compact = HomePalette.isCompact(context);

    // 外层可滚 + 居中：小屏或大字号下这张固定内容的卡顶不住时，
    // 让它能滚而不是把 Column 撑爆。
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Container(
          padding: EdgeInsets.all(compact ? 20 : 32),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(HomeT.radiusTile),
            border: Border.all(color: p.hairline, width: 1),
            boxShadow: [
              BoxShadow(
                color: p.ink.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Ionicons.hardware_chip_outline,
                size: 48,
                color: p.neutralGlyph,
              ),
              const SizedBox(height: 16),
              Text(
                '暂无设备',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '扫描设备上的二维码添加',
                style: TextStyle(
                  fontSize: 13,
                  color: p.inkSecondary,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: emptyScanActionKey,
                style: FilledButton.styleFrom(
                  backgroundColor: HomeT.accentStart,
                ),
                onPressed: controller.scanAndAddDevice,
                icon: const Icon(Ionicons.scan_outline),
                label: const Text('扫码添加'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 紧凑单列设备列表
  Widget _buildDeviceCompactList(
    BuildContext context,
    HomeController controller,
  ) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 8),
      itemCount: controller.deviceList.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _buildCompactDeviceItem(context, controller, index),
        );
      },
    );
  }

  /// 紧凑设备项
  Widget _buildCompactDeviceItem(
    BuildContext context,
    HomeController controller,
    int index, {
    bool showDragHandle = false,
  }) {
    return Obx(() {
      final device = controller.deviceList[index];
      final isSelected = controller.selectedDeviceIndex.value == index;
      final p = HomePalette.of(context);

      return GestureDetector(
        onTap: controller.isReordering.value
            ? null
            : () => controller.selectDevice(index),
        onLongPress: controller.isReordering.value
            ? null
            : () => _showNoteEditDialog(context, controller, device),
        child: Container(
          key: deviceTileKey(device.id),
          // vertical 11：命中面积只增不减 —— 测试把 60.0（选中）/ 57.0（未选）
          // 钉成下限。这两个数是改版后实测的，不是从旧几何推的：Container 的
          // 装饰描边不参与布局，改版前无论 2px 还是 1.6px 描边，行高都是
          // 36 + 2×10 = 56，所以这道护栏比要求更严，而不是"等于旧值"。
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            // 浅色下选中不换填充（当年那版淡蓝 `#F5FAFF` 对页面只有 1.118，选中反而糊回去），
            // 由描边 + 勾选 + 抬升两个通道表达；深色仍提亮一档。
            color: p.tileFill(isSelected: isSelected),
            borderRadius: BorderRadius.circular(HomeT.radiusTile),
            border: Border.all(
              // 选中描边是非文字指示元素，底线 3.0：primary 蓝压在本体色上只有 2.66。
              color: isSelected ? p.brandInk : p.hairline,
              width: isSelected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? HomeT.accentStart.withValues(alpha: 0.22)
                    : p.ink.withValues(alpha: 0.06),
                blurRadius: isSelected ? 14 : 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: p.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Ionicons.hardware_chip_outline,
                  color: isSelected ? p.brandInk : p.neutralGlyph,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  device.note?.isNotEmpty == true
                      ? device.note!
                      : device.formattedName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: p.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!controller.isReordering.value) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _showDeviceDetailSheet(context, device),
                  child: Container(
                    key: deviceDetailKey(device.id),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: p.tint,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.hairline, width: 1),
                    ),
                    child: Icon(
                      Ionicons.information_circle_outline,
                      size: 14,
                      color: p.neutralGlyph,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () =>
                      _showNoteEditDialog(context, controller, device),
                  child: Container(
                    key: deviceEditKey(device.id),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      // 静止条目本身就是 card 面，再铺 card 等于隐形，只剩一条描边。
                      color: p.tint,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.hairline, width: 1),
                    ),
                    child: Icon(
                      Ionicons.create_outline,
                      size: 14,
                      color: p.neutralGlyph,
                    ),
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 8),
                  Container(
                    key: deviceCheckMarkerKey(device.id),
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: p.markerFill,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Ionicons.checkmark,
                      size: 14,
                      color: p.markerInk,
                    ),
                  ),
                ],
              ],
              if (showDragHandle) ...[
                const SizedBox(width: 8),
                Icon(
                  Ionicons.menu_outline,
                  size: 20,
                  color: p.neutralGlyph,
                ),
              ],
            ],
          ),
        ),
      );
    });
  }

  /// 双列密集网格
  Widget _buildDeviceGridLayout(
    BuildContext context,
    HomeController controller,
  ) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.4,
      ),
      itemCount: controller.deviceList.length,
      itemBuilder: (context, index) {
        return _buildGridDeviceItem(context, controller, index);
      },
    );
  }

  Widget _buildGridDeviceItem(
    BuildContext context,
    HomeController controller,
    int index,
  ) {
    return Obx(() {
      final device = controller.deviceList[index];
      final isSelected = controller.selectedDeviceIndex.value == index;
      final p = HomePalette.of(context);

      return GestureDetector(
        onTap: () => controller.selectDevice(index),
        onLongPress: () =>
            _showNoteEditDialog(context, controller, device),
        child: Container(
          key: deviceTileKey(device.id),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: p.tileFill(isSelected: isSelected),
            borderRadius: BorderRadius.circular(HomeT.radiusTile),
            border: Border.all(
              // 选中描边是非文字指示元素，底线 3.0：primary 蓝压在本体色上只有 2.66。
              color: isSelected ? p.brandInk : p.hairline,
              width: isSelected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? HomeT.accentStart.withValues(alpha: 0.22)
                    : p.ink.withValues(alpha: 0.06),
                blurRadius: isSelected ? 14 : 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                Ionicons.hardware_chip_outline,
                size: 18,
                color: isSelected ? p.brandInk : p.neutralGlyph,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  device.note?.isNotEmpty == true
                      ? device.note!
                      : device.formattedName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: p.ink,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              GestureDetector(
                onTap: () => _showDeviceDetailSheet(context, device),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  key: deviceDetailKey(device.id),
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Ionicons.information_circle_outline,
                    size: 16,
                    color: isSelected ? p.brandInk : p.neutralGlyph,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  Ionicons.checkmark_circle,
                  size: 16,
                  color: p.markerFill,
                ),
            ],
          ),
        ),
      );
    });
  }

  /// 排序模式：单列可拖列表
  Widget _buildReorderList(
    BuildContext context,
    HomeController controller,
  ) {
    final p = HomePalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          // 规格要求排序提示落在"和平常浏览不同的一块面"上。card 底 + hairline
          // 描边和静止条目长得一模一样，看着像浏览态本身；这里改成品牌色模式条，
          // 离顶带 3.51、离本体色 4.09、离白条目 4.80，白字压在自己最浅停靠点也有 4.80。
          child: Container(
            key: reorderHintKey,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: p.accentFill,
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
              border: Border.all(color: p.brandInk, width: 1.2),
            ),
            child: const Text(
              '拖动调整顺序',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
        Expanded(
          child: Obx(() {
            return ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 8),
              buildDefaultDragHandles: false,
              itemCount: controller.deviceList.length,
              onReorder: controller.reorderDevices,
              itemBuilder: (context, index) {
                final device = controller.deviceList[index];
                return Padding(
                  key: ValueKey(device.id),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ReorderableDragStartListener(
                    index: index,
                    child: _buildCompactDeviceItem(
                      context,
                      controller,
                      index,
                      showDragHandle: true,
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ],
    );
  }

  /// 显示备注编辑对话框
  void _showNoteEditDialog(
    BuildContext context,
    HomeController controller,
    DeviceModel device,
  ) {
    showDialog(
      context: context,
      builder: (context) =>
          _NoteEditDialog(device: device, controller: controller),
    );
  }

  /// 操作按钮
  ///
  /// 渐变由外层 DecoratedBox 绘制，按钮本身留透明底：
  /// 这样 FilledButton 的 onPressed==null 禁用语义、ripple、focus
  /// 和标签布局全部保留（见 design.md D6）。
  Widget _buildActionButton(BuildContext context, HomeController controller) {
    return Obx(() {
      final isDrinking = controller.isDrinking.value;
      final hasDevice = controller.currentDevice != null;
      final p = HomePalette.of(context);
      final compact = HomePalette.isCompact(context);
      final radius = BorderRadius.circular(compact ? 22 : 26);

      final decoration = !hasDevice
          ? BoxDecoration(
              color: p.disabled,
              borderRadius: radius,
            )
          : isDrinking
          ? BoxDecoration(
              color: HomeT.settle,
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: HomeT.settle.withValues(alpha: 0.30),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            )
          : BoxDecoration(
              gradient: p.accentFill,
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: HomeT.accentEnd.withValues(alpha: 0.32),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            );

      final labelColor = hasDevice ? Colors.white : p.disabledInk;

      return DecoratedBox(
        key: primaryActionKey,
        decoration: decoration,
        child: SizedBox(
          width: double.infinity,
          height: compact ? 56 : 64,
          child: FilledButton(
            onPressed: hasDevice
                ? (isDrinking ? controller.stopDrinking : controller.startDrinking)
                : null,
            // 圆角必须与外层一致，否则 ripple 会按主题默认的 16 被裁掉一角。
            style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  // 不给 disabledBackgroundColor 的话，M3 默认会给禁用态铺一层
                  // onSurface@0.12，正好盖掉外层的中性底与标签配色。
                  disabledBackgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: radius),
                ).copyWith(
                  // 强调面上按压波纹要用白色，主题默认的 onSurface 叠色在深色
                  // 底上几乎是黑的。
                  overlayColor: WidgetStatePropertyAll(
                    Colors.white.withValues(alpha: 0.24),
                  ),
                ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isDrinking ? Ionicons.stop_circle : Ionicons.play_circle,
                  size: 26,
                  color: labelColor,
                ),
                const SizedBox(width: 12),
                Text(
                  isDrinking ? '结算' : '开始接水',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  /// 底部功能按钮
  Widget _buildBottomActions(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);
    final style = TextButton.styleFrom(
      // 次级入口是文字，压在本体色上必须过 4.5；默认 primary 蓝只有 2.66。
      foregroundColor: p.brandInk,
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton.icon(
          style: style,
          onPressed: () => _showDeviceManageSheet(context, controller),
          icon: const Icon(Ionicons.grid_outline, size: 18),
          label: const Text('管理设备'),
        ),
        const SizedBox(width: 20),
        TextButton.icon(
          style: style,
          onPressed: controller.scanAndAddDevice,
          icon: const Icon(Ionicons.scan_outline, size: 18),
          label: const Text('扫码添加'),
        ),
      ],
    );
  }

  /// 打开只读设备详情弹层。数据取自首页已加载的列表，不发新请求。
  void _showDeviceDetailSheet(BuildContext context, DeviceModel device) {
    showCupertinoModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => DeviceDetailSheet(device: device),
    );
  }

  /// 显示设备管理弹窗
  void _showDeviceManageSheet(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);

    showCupertinoModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Material(
        key: deviceManageSheetKey,
        // 抽屉面 = 卡片面：沿用全局 scaffold 底（#F5F9FF）离新本体色只有 1.111。
        color: p.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                key: sheetGrabberKey,
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  // 拖拽条走 tint：比抽屉面深 1.214（深色 1.390）。
                  // 它当初定下来时 hairline 压在白卡上只有 1.133，肉眼看不见；
                  // round 3 把 hairline 提到 1.34 之后 tint 仍是更深的那一档。
                  color: p.tint,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '设备管理',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 16),
              Obx(() {
                if (controller.deviceList.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      children: [
                        Icon(
                          Ionicons.hardware_chip_outline,
                          size: 48,
                          color: p.neutralGlyph,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '暂无设备',
                          style: TextStyle(fontSize: 15, color: p.ink),
                        ),
                      ],
                    ),
                  );
                }

                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.4,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: controller.deviceList.length,
                    itemBuilder: (context, index) {
                      final device = controller.deviceList[index];

                      return ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: p.tint,
                            borderRadius: BorderRadius.circular(HomeT.radiusChip),
                          ),
                          child: Icon(
                            Ionicons.hardware_chip_outline,
                            color: p.neutralGlyph,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                device.formattedName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                              ),
                            ),
                            if (controller.defaultDeviceId.value == device.id)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text(
                                  '默认设备',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.brandInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          device.note?.isNotEmpty == true
                              ? '${device.note} · ID: ${device.id}'
                              : 'ID: ${device.id}',
                          style: TextStyle(fontSize: 13, color: p.inkSecondary),
                        ),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () async {
                                    if (controller.defaultDeviceId.value ==
                                        device.id) {
                                      await controller.clearDefaultDevice();
                                    } else {
                                      await controller.setDefaultDevice(device);
                                    }
                                  },
                                  child: Text(
                                    controller.defaultDeviceId.value == device.id
                                        ? '取消默认'
                                        : '设为默认',
                                  ),
                                ),
                                IconButton(
                                  tooltip: '删除设备',
                                  icon: Icon(
                                    Ionicons.trash_outline,
                                    color: p.destructive,
                                  ),
                                  onPressed: () {
                                    _showDeleteConfirm(context, controller, device);
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              }),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    controller.scanAndAddDevice();
                  },
                  icon: const Icon(Ionicons.add),
                  label: const Text('添加新设备'),
                  style: FilledButton.styleFrom(
                    // 主题的 primary 底配白字只有 3.12:1，实色按钮统一深一档。
                    backgroundColor: HomeT.accentStart,
                    minimumSize: const Size(double.infinity, 50),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 删除确认
  void _showDeleteConfirm(BuildContext context, HomeController controller, device) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        // 对话框底色取自页面 token：主题的 surface 是全局 #F5F9FF，
        // 在新的本体色旁边会露出第三层灰。
        backgroundColor: HomePalette.of(context).card,
        title: const Text('确认删除'),
        content: Text('确定要删除设备 "${device.formattedName}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            // 不吃主题 primary（#2196F3 压在白色对话框面上只有 3.12），
            // 统一到页面自己的品牌墨：浅色 6.97，深色 6.67。
            style: TextButton.styleFrom(
              foregroundColor: HomePalette.of(context).brandInk,
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              controller.removeDevice(device);
            },
            style: TextButton.styleFrom(
              foregroundColor: HomePalette.of(context).destructive,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  /// 显示设置弹窗
  void _showSettingsSheet(BuildContext context, HomeController controller) {
    final p = HomePalette.of(context);

    showCupertinoModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Material(
        key: settingsSheetKey,
        color: p.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              const SizedBox(height: 12),
              Container(
                key: sheetGrabberKey,
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  // 拖拽条走 tint：比抽屉面深 1.214（深色 1.390）。
                  // 它当初定下来时 hairline 压在白卡上只有 1.133，肉眼看不见；
                  // round 3 把 hairline 提到 1.34 之后 tint 仍是更深的那一档。
                  color: p.tint,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '设置',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 16),
              _buildSettingsRow(
                context,
                key: settingsAccountsKey,
                icon: Ionicons.people_outline,
                label: '账号管理',
                onTap: () {
                  Navigator.pop(context);
                  Get.to(() => const AccountPage());
                },
              ),
              const SizedBox(height: 8),
              _buildSettingsRow(
                context,
                key: settingsRecordsKey,
                icon: Ionicons.receipt_outline,
                label: '积分与消费记录',
                onTap: () async {
                  Navigator.pop(context);
                  await Get.to(() => const ScoreRecordsPage());
                  unawaited(controller.refreshBalances());
                  unawaited(controller.refreshUsageSummary());
                },
              ),
              const SizedBox(height: 8),
              _buildSettingsRow(
                context,
                key: settingsWalletKey,
                icon: Ionicons.card_outline,
                label: '钱包与充值',
                onTap: () async {
                  Navigator.pop(context);
                  await Get.to(() => const WalletPage());
                  unawaited(controller.refreshBalances());
                  unawaited(controller.refreshUsageSummary());
                },
              ),
              const SizedBox(height: 8),
              _buildSettingsRow(
                context,
                key: settingsDiagnosticsKey,
                icon: Ionicons.bug_outline,
                label: '故障诊断',
                onTap: () {
                  Navigator.pop(context);
                  _showDiagnosticsDialog(context);
                },
              ),
              const SizedBox(height: 8),
              _buildSettingsRow(
                context,
                key: settingsAboutKey,
                icon: Ionicons.information_circle_outline,
                label: '关于',
                onTap: () {
                  Navigator.pop(context);
                  _showAboutDialog(context);
                },
              ),
              const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 设置弹层的一个选项行：与首页设备条目同源的 tint 圆角块、左图标右箭头，
  /// 整行可点，替代默认 ListTile 的内边距和水波纹。
  Widget _buildSettingsRow(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final p = HomePalette.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        key: key,
        color: p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(icon, size: 20, color: p.brandInk),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Icon(
                  Ionicons.chevron_forward_outline,
                  size: 16,
                  color: p.neutralGlyph,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 最近设备操作失败记录：提示消失后仍可复制给开发者定位。
  void _showDiagnosticsDialog(BuildContext context) {
    showDiagnosticsHistoryDialog(log: DiagnosticLog(), context: context);
  }

  /// 关于对话框
  void _showAboutDialog(BuildContext context) {
    final p = HomePalette.of(context);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        // 对话框底色取自页面 token：主题的 surface 是全局 #F5F9FF，
        // 在新的本体色旁边会露出第三层灰。
        backgroundColor: p.card,
        title: Row(
          children: [
            Container(
              key: aboutAppIconKey,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.tint,
                borderRadius: BorderRadius.circular(HomeT.radiusChip),
              ),
              child: Icon(
                Icons.water_drop_rounded,
                color: p.brandInk,
              ),
            ),
            const SizedBox(width: 12),
            const Text('智能饮水'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('版本: ${AppInfo.version}'),
            const SizedBox(height: 8),
            const Text('惠生活798喝水功能的第三方客户端'),
            const SizedBox(height: 4),
            Text(
              '官方广告太多，所以做了这个简洁版',
              style: TextStyle(
                fontSize: 13,
                color: p.inkSecondary,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () => _launchUrl('https://github.com/tunecc/drink_798'),
              child: Row(
                children: [
                  Icon(Ionicons.logo_github, size: 18, color: p.brandInk),
                  const SizedBox(width: 8),
                  Text(
                    'GitHub 开源地址',
                    style: TextStyle(
                      color: p.brandInk,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: HomePalette.of(context).brandInk,
            ),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  /// 打开URL
  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

/// 备注编辑对话框。
///
/// 原来是对话框 builder 里手建的 TextEditingController，路由关掉也没人回收；
/// 交给 State 持有，dispose 里还掉。
class _NoteEditDialog extends StatefulWidget {
  const _NoteEditDialog({required this.device, required this.controller});

  final DeviceModel device;
  final HomeController controller;

  @override
  State<_NoteEditDialog> createState() => _NoteEditDialogState();
}

class _NoteEditDialogState extends State<_NoteEditDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.device.note ?? '',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    // 主题的输入框底是纯白 / #1F1F1F，压在对话框上分不出边界；这里用本体色，
    // 比对话框面低一档，副文字压在上面仍然达标。
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(HomeT.radiusChip),
      borderSide: BorderSide(color: p.hairline),
    );

    return AlertDialog(
      // 对话框底色取自页面 token：主题的 surface 是全局 #F5F9FF，
      // 在新的本体色旁边会露出第三层灰。
      backgroundColor: p.card,
      title: Text(
        '编辑备注 - ${widget.device.formattedName}',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
      ),
      content: TextField(
        controller: _text,
        style: TextStyle(color: p.ink),
        decoration: InputDecoration(
          hintText: '为设备添加备注',
          hintStyle: TextStyle(color: p.inkSecondary),
          prefixIcon: Icon(Ionicons.create_outline, color: p.neutralGlyph),
          filled: true,
          fillColor: p.page,
          counterStyle: TextStyle(color: p.inkSecondary),
          enabledBorder: fieldBorder,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(HomeT.radiusChip),
            borderSide: BorderSide(color: p.brandInk, width: 1.6),
          ),
        ),
        maxLength: 20,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: p.brandInk),
          child: const Text('取消'),
        ),
        FilledButton(
          // 主题的 primary 底配白字只有 3.12:1，实色按钮统一走深一档的品牌蓝。
          style: FilledButton.styleFrom(backgroundColor: HomeT.accentStart),
          onPressed: () {
            widget.controller.saveDeviceNote(widget.device.id, _text.text);
            Navigator.pop(context);
            Get.snackbar(
              '成功',
              '备注已保存',
              snackPosition: SnackPosition.BOTTOM,
              duration: const Duration(seconds: 1),
              backgroundColor: HomePromptColors.success,
              colorText: HomePromptColors.label,
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 气泡动画组件
class _BubbleAnimation extends StatefulWidget {
  const _BubbleAnimation();

  @override
  State<_BubbleAnimation> createState() => _BubbleAnimationState();
}

class _BubbleAnimationState extends State<_BubbleAnimation>
    with TickerProviderStateMixin {
  final List<_Bubble> _bubbles = [];
  Timer? _timer;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _startAnimation();
  }

  void _startAnimation() {
    _timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (mounted && _bubbles.length < 30) {
        setState(() {
          _bubbles.add(_Bubble(
            x: _random.nextDouble() * (MediaQuery.of(context).size.width - 50),
            size: _random.nextDouble() * 30 + 10,
            controller: AnimationController(
              duration: Duration(seconds: (_random.nextInt(3) + 2)),
              vsync: this,
            )..forward(),
          ));
        });

        // 移除已完成的气泡
        _bubbles.removeWhere((bubble) {
          if (bubble.controller.isCompleted) {
            bubble.controller.dispose();
            return true;
          }
          return false;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (var bubble in _bubbles) {
      bubble.controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: _bubbles.map((bubble) {
        return AnimatedBuilder(
          animation: bubble.controller,
          builder: (context, child) {
            final progress = bubble.controller.value;
            return Positioned(
              left: bubble.x + sin(progress * 4 * pi) * 20,
              bottom: progress * MediaQuery.of(context).size.height,
              child: Opacity(
                opacity: 1 - progress,
                child: Container(
                  width: bubble.size,
                  height: bubble.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // 气泡压在新的深水渐变上，用白色系才读得出"水里冒泡"；
                    // 旧的 primary 蓝半透明在新底色上几乎看不见。
                    gradient: RadialGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.34),
                        Colors.white.withValues(alpha: 0.14),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.42),
                      width: 1,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      }).toList(),
    );
  }
}

class _Bubble {
  final double x;
  final double size;
  final AnimationController controller;

  _Bubble({
    required this.x,
    required this.size,
    required this.controller,
  });
}
