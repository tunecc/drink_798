import 'package:flutter/material.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/models/water_estimate.dart';
import '../home/home_palette.dart';
import '../shared/water_motion.dart';
import '../shared/water_ui.dart';

/// 设置弹层的测试锚点。
const waterEstimateSettingsKey = Key('waterEstimateSettings');
const waterEstimateVisibleKey = Key('waterEstimateVisible');
const waterEstimateAmountFieldKey = Key('waterEstimateAmountField');
const waterEstimateVolumeFieldKey = Key('waterEstimateVolumeField');
const waterEstimateSaveKey = Key('waterEstimateSave');
const waterEstimateResetKey = Key('waterEstimateReset');

/// 打开预估水量设置；保存时返回新设置，取消返回 null。
///
/// 与其他底部弹层一样经 [showWaterSheet] 打开，圆角、拖拽条、遮罩与
/// 进出场时长保持一致。
Future<WaterEstimate?> showWaterEstimateSettingsSheet(
  BuildContext context, {
  required WaterEstimate initial,
}) {
  return showWaterSheet<WaterEstimate>(
    context: context,
    showGrabber: true,
    child: WaterEstimateSettingsSheet(initial: initial),
  );
}

/// 预估水量设置：显示开关与金额/水量比例。
class WaterEstimateSettingsSheet extends StatefulWidget {
  const WaterEstimateSettingsSheet({super.key, required this.initial});

  final WaterEstimate initial;

  @override
  State<WaterEstimateSettingsSheet> createState() =>
      _WaterEstimateSettingsSheetState();
}

class _WaterEstimateSettingsSheetState extends State<WaterEstimateSettingsSheet> {
  late bool _visible;
  late final TextEditingController _amountController;
  late final TextEditingController _volumeController;

  @override
  void initState() {
    super.initState();
    _visible = widget.initial.visible;
    _amountController = TextEditingController(
      text: _editableNumber(widget.initial.amountYuan),
    );
    _volumeController = TextEditingController(
      text: _editableNumber(widget.initial.volumeMl),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _volumeController.dispose();
    super.dispose();
  }

  static String _editableNumber(double value) {
    if (!value.isFinite) return '';
    final fixed = value.toStringAsFixed(4);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  double? _parsePositive(String text) {
    final value = double.tryParse(text.trim());
    if (value == null || !value.isFinite || value <= 0) return null;
    return value;
  }

  void _reset() {
    setState(() {
      _amountController.text = _editableNumber(
        WaterEstimate.defaultAmountYuan,
      );
      _volumeController.text = _editableNumber(
        WaterEstimate.defaultVolumeMl,
      );
    });
  }

  double? get _amount => _parsePositive(_amountController.text);

  double? get _volume => _parsePositive(_volumeController.text);

  /// 金额与水量都有效，且换算比例本身可计算。
  bool get _valid {
    final amount = _amount;
    final volume = _volume;
    if (amount == null || volume == null) return false;
    return WaterEstimate(
      visible: _visible,
      amountYuan: amount,
      volumeMl: volume,
    ).ratioValid;
  }

  void _save() {
    if (!_valid) return;
    Navigator.of(context).pop(
      WaterEstimate(
        visible: _visible,
        amountYuan: _amount!,
        volumeMl: _volume!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = HomePalette.of(context);
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(HomeT.radiusChip),
      borderSide: BorderSide(color: p.hairline),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(HomeT.radiusChip),
      borderSide: BorderSide(color: p.brandInk, width: 1.6),
    );
    final labelStyle = TextStyle(color: p.inkSecondary, fontSize: 13);
    final errorStyle = TextStyle(color: p.destructive, fontSize: 12);

    return SafeArea(
      key: waterEstimateSettingsKey,
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: p.tint,
                    borderRadius: BorderRadius.circular(HomeT.radiusChip),
                  ),
                  child: Icon(
                    Ionicons.water_outline,
                    size: 20,
                    color: p.brandInk,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '预估水量设置',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '仅用于把消费金额换算成估算水量，不影响真实计费与结算。',
              style: TextStyle(fontSize: 12, color: p.inkSecondary, height: 1.4),
            ),
            const SizedBox(height: 12),
            WaterPressable(
              child: Material(
                color: p.tint,
                borderRadius: BorderRadius.circular(HomeT.radiusTile),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: waterEstimateVisibleKey,
                  onTap: () {
                    WaterHaptics.selection();
                    setState(() => _visible = !_visible);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '显示预估水量',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '关闭后首页、用水历史与记录页不再显示水量',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _visible,
                          onChanged: (value) {
                            WaterHaptics.selection();
                            setState(() => _visible = value);
                          },
                          activeTrackColor: p.brandInk,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: waterEstimateAmountFieldKey,
                    controller: _amountController,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(color: p.ink),
                    decoration: InputDecoration(
                      labelText: '金额',
                      suffixText: '元',
                      labelStyle: labelStyle,
                      suffixStyle: labelStyle,
                      errorStyle: errorStyle,
                      errorText: _amount == null ? '请输入大于 0 的数字' : null,
                      filled: true,
                      fillColor: p.page,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                      focusedBorder: focusedBorder,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 16,
                  ),
                  child: Text('≈', style: TextStyle(color: p.inkSecondary)),
                ),
                Expanded(
                  child: TextField(
                    key: waterEstimateVolumeFieldKey,
                    controller: _volumeController,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(color: p.ink),
                    decoration: InputDecoration(
                      labelText: '水量',
                      suffixText: 'ml',
                      labelStyle: labelStyle,
                      suffixStyle: labelStyle,
                      errorStyle: errorStyle,
                      errorText: _volume == null ? '请输入大于 0 的数字' : null,
                      filled: true,
                      fillColor: p.page,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                      focusedBorder: focusedBorder,
                    ),
                  ),
                ),
              ],
            ),
            if (_amount != null && _volume != null && !_valid)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '换算比例过大或过小，请调整金额或水量。',
                  style: TextStyle(fontSize: 12, color: p.destructive),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '默认 ¥0.16 ≈ 500 ml。设置适用于全部账号和设备，只影响水量展示，'
              '不改变实际消费金额；历史水量按当前比例重新估算。'
              '冷热水单价不同的设备混用时，建议关闭预估水量。',
              style: TextStyle(fontSize: 12, color: p.inkSecondary, height: 1.4),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                TextButton(
                  key: waterEstimateResetKey,
                  onPressed: () {
                    WaterHaptics.light();
                    _reset();
                  },
                  style: TextButton.styleFrom(foregroundColor: p.brandInk),
                  child: const Text('恢复默认比例'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(foregroundColor: p.brandInk),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: waterEstimateSaveKey,
                  onPressed: _valid
                      ? () {
                          WaterHaptics.success();
                          _save();
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.isDark
                        ? p.brandInk
                        : HomeT.accentStart,
                    foregroundColor: p.isDark ? p.page : Colors.white,
                  ),
                  child: const Text('保存'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
