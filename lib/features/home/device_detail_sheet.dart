import 'package:flutter/material.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/device_model.dart';
import '../../core/models/device_part.dart';
import '../../core/utils/device_mode_label.dart';
import 'home_palette.dart';

/// 设备详情弹层的根表面。测试靠它确认弹层已经打开。
const deviceDetailSheetKey = Key('deviceDetailSheet');

/// 关闭按钮的命中区。
const deviceDetailCloseKey = Key('deviceDetailClose');

/// 无通道配置时的空态。
const deviceDetailEmptyKey = Key('deviceDetailEmpty');

/// 单个通道行。用设备 ID + 序号定位，避免通道重名时取错行。
Key deviceDetailPartKey(String deviceId, int index) =>
    Key('deviceDetailPart-$deviceId-$index');

/// 只读的设备详情：基础信息 + 通道（单价 / 模式）。
///
/// 数据全部来自首页 `master` 已加载的 [DeviceModel]，弹层自身不发请求，
/// 也不提供切换模式、启动或充值入口。
class DeviceDetailSheet extends StatelessWidget {
  const DeviceDetailSheet({super.key, required this.device});

  final DeviceModel device;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.6;

    return Material(
      key: deviceDetailSheetKey,
      color: p.card,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(HomeT.radiusCard),
        topRight: Radius.circular(HomeT.radiusCard),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.tint,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '设备详情',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ),
                  _CloseButton(p: p),
                ],
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DeviceHeading(device: device, p: p),
                      const SizedBox(height: 16),
                      _InfoRow(label: '地址', value: device.address, p: p),
                      _InfoRow(
                        label: '设备编号',
                        value: device.id.isEmpty ? null : device.id,
                        p: p,
                      ),
                      _StatusRow(label: '状态', device: device, p: p),
                      if (_serverMemo(device) != null)
                        _InfoRow(
                          label: '设备备注',
                          value: _serverMemo(device),
                          p: p,
                        ),
                      const SizedBox(height: 20),
                      Text(
                        '通道',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (device.hasParts)
                        ..._buildParts(device)
                      else
                        _EmptyParts(p: p),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 本地备注已经作为显示名，服务端备注只在两者不同时单独展示。
  static String? _serverMemo(DeviceModel device) {
    final memo = device.memo;
    if (memo == null || memo.isEmpty) return null;
    if (memo == device.note) return null;
    return memo;
  }

  static List<Widget> _buildParts(DeviceModel device) {
    return List<Widget>.generate(device.parts.length, (index) {
      final part = device.parts[index];
      return Padding(
        key: deviceDetailPartKey(device.id, index),
        padding: EdgeInsets.only(
          bottom: index == device.parts.length - 1 ? 0 : 8,
        ),
        child: _PartTile(part: part, unit: device.unit),
      );
    });
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.p});

  final HomePalette p;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: deviceDetailCloseKey,
      onTap: () => Navigator.pop(context),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(Ionicons.close_outline, size: 20, color: p.neutralGlyph),
      ),
    );
  }
}

class _DeviceHeading extends StatelessWidget {
  const _DeviceHeading({required this.device, required this.p});

  final DeviceModel device;
  final HomePalette p;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: p.tint,
            borderRadius: BorderRadius.circular(HomeT.radiusChip),
          ),
          child: Icon(
            Ionicons.hardware_chip_outline,
            size: 20,
            color: p.brandInk,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            device.displayName,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, required this.p});

  final String label;
  final String? value;
  final HomePalette p;

  @override
  Widget build(BuildContext context) {
    final text = (value == null || value!.isEmpty) ? '未提供' : value!;
    final provided = value != null && value!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: p.inkSecondary),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: provided ? p.ink : p.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.label,
    required this.device,
    required this.p,
  });

  final String label;
  final DeviceModel device;
  final HomePalette p;

  @override
  Widget build(BuildContext context) {
    final color =
        device.isDisabled
            ? p.destructive
            : device.isOffline || device.status < 0
            ? p.neutralGlyph
            : p.brandInk;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: p.inkSecondary),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: p.tint,
              borderRadius: BorderRadius.circular(HomeT.radiusChip),
            ),
            child: Text(
              device.statusLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({required this.part, required this.unit});

  final DevicePart part;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final name = part.name.isEmpty ? '未命名通道' : part.name;
    final suffix = (unit == null || unit!.isEmpty) ? '' : '/$unit';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  deviceModeLabel(part.mode),
                  style: TextStyle(fontSize: 12, color: p.inkSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '¥${part.rate.toStringAsFixed(2)}$suffix',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: p.brandInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyParts extends StatelessWidget {
  const _EmptyParts({required this.p});

  final HomePalette p;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: deviceDetailEmptyKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(HomeT.radiusTile),
      ),
      child: Column(
        children: [
          Icon(Ionicons.water_outline, size: 28, color: p.neutralGlyph),
          const SizedBox(height: 8),
          Text('暂无通道详情', style: TextStyle(fontSize: 14, color: p.ink)),
          const SizedBox(height: 4),
          Text(
            '服务端未下发该设备的单价与模式',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }
}
