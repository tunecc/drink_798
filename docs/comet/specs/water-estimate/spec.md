# water-estimate Specification

## Purpose

定义预估水量的设置与换算：用户可以隐藏预估水量，或自定义“金额 ↔ 水量”的统一比例；应用在首页统计、用水历史、消费记录与接水完成提示中按当前设置展示估算水量。估算只用于展示，不参与真实计费，也不读取设备真实流量。

## Requirements

### Requirement: Estimate settings are global and persisted

应用 SHALL 保存一组全局预估水量设置：`visible`（默认 `true`）、`amountYuan`（默认 `0.16`）、`volumeMl`（默认 `500`）。设置 SHALL 适用于全部账号与设备，不随账号切换而改变。设置 SHALL 持久化到本地，应用重启后继续生效。设置缺失或无法解析时 SHALL 回退到默认值。

#### Scenario: Defaults on first use

验收：A14

- **WHEN** 应用首次运行且没有保存过设置
- **THEN** 预估水量可见，比例为 `¥0.16 ↔ 500 ml`

#### Scenario: Settings survive restart

验收：A14

- **WHEN** 用户保存 `visible=false`、`amount=0.20`、`volume=1000`
- **THEN** 重启应用后仍使用该设置

#### Scenario: Corrupted stored settings

验收：A14

- **WHEN** 本地保存的设置缺字段或无法解析为有效数字
- **THEN** 对应字段回退到默认值
- **AND** 应用不因设置损坏而崩溃

### Requirement: Settings entry and dialog

用水历史页 SHALL 在右上角提供预估水量设置入口。设置对话框 SHALL 包含“显示预估水量”开关、金额输入、对应水量输入、“恢复默认比例”和说明文字。金额与水量 SHALL 为有限正数；任一无效或比例无法计算时，保存按钮 SHALL 不可用并显示校验提示。说明文字 SHALL 明确：设置适用于全部账号和设备，只影响展示，不改变实际消费金额，历史水量按当前比例重新估算；冷热水单价不同的设备混用时建议关闭。

#### Scenario: Open settings from history

验收：A14

- **WHEN** 用户打开用水历史页并点击右上角设置入口
- **THEN** 显示预估水量设置对话框
- **AND** 输入框预填当前设置

#### Scenario: Invalid amount or volume

验收：A14

- **WHEN** 金额为空、为零、为负数或非数字
- **THEN** 保存按钮不可用，输入框显示错误提示
- **AND** 关闭对话框不会改变已保存设置

#### Scenario: Restore defaults

验收：A14

- **WHEN** 用户点击“恢复默认比例”
- **THEN** 金额与水量输入恢复为 `0.16` 与 `500`
- **AND** 用户仍可继续编辑或保存

#### Scenario: Hide estimate

验收：A14

- **WHEN** 用户关闭“显示预估水量”并保存
- **THEN** 所有相关界面不再显示水量文字
- **AND** 金额与消费统计保持不变

### Requirement: Estimate conversion and formatting

估算水量 SHALL 按当前设置换算：`毫升 = floor(花费积分 / 1000 × 水量 ÷ 金额)`；花费积分与金额按 `1000 积分 = ¥1.00` 对齐。不足 1000 ml 时 SHALL 四舍五入到最接近的 10 ml 并以 `ml` 展示；达到 1000 ml 时 SHALL 以 `L` 展示并保留一位小数；花费为零时 SHALL 显示 `0 ml`。估算关闭时 SHALL 不显示任何水量文字。

#### Scenario: Default ratio

验收：A14

- **WHEN** 使用默认比例且一条记录花费 `¥0.16`
- **THEN** 估算水量显示 `500 ml`

#### Scenario: Custom ratio

验收：A14

- **WHEN** 设置为 `¥0.20 ↔ 1000 ml`，一条记录花费 `¥0.16`
- **THEN** 估算水量显示 `800 ml`

#### Scenario: Litre formatting

验收：A14

- **WHEN** 估算水量达到 1000 ml
- **THEN** 以 `L` 展示并保留一位小数

#### Scenario: Negative or zero cost

验收：A14

- **WHEN** 记录花费为零或无法解析
- **THEN** 估算水量显示 `0 ml` 或不展示
- **AND** 不显示负数水量

### Requirement: Estimate applies to all usage surfaces

估算水量 SHALL 应用于：首页“今日用水”卡、用水历史页汇总与每条记录、积分与消费记录页的按账号消费统计、接水完成后的消费提示。接水完成提示 SHALL 以 water-notice 规格定义的账单式通知呈现：显示消费金额，估算可见时附带“水量约 …”一行；关闭估算时 SHALL 只显示消费金额，不出现水量；零费用时 SHALL 显示“本次未产生费用”，不附加金额与水量。修改设置后，所有界面 SHALL 使用新比例重新计算，历史记录也 SHALL 按当前比例重新估算，实际消费金额 SHALL 保持不变。

#### Scenario: Home and history use new ratio

验收：A14

- **WHEN** 用户修改比例后返回首页或用水历史页
- **THEN** 今日卡、汇总卡与记录项显示新比例下的水量
- **AND** 金额文字不变

#### Scenario: Completion prompt

验收：A6

- **WHEN** 一次接水完成并取得消费金额
- **THEN** 估算可见时提示包含消费金额与估算水量
- **AND** 估算关闭时只提示消费金额

#### Scenario: Zero-cost completion

验收：A6

- **WHEN** 本次接水未产生费用
- **THEN** 提示“本次未产生费用”
- **AND** 不显示水量

### Requirement: Estimate UI stays readable

设置入口与对话框 SHALL 在浅色、深色、紧凑布局、大字号和软键盘弹出时保持可用，不溢出或遮挡保存操作。关键控件 SHALL 提供稳定 Key 供测试定位。

#### Scenario: Compact layout with keyboard

验收：A14

- **WHEN** 在 320×568 设备上打开对话框并弹出数字键盘
- **THEN** 输入框、校验提示与保存按钮仍可滚动到并操作
- **AND** 不出现布局溢出

#### Scenario: Dark mode

验收：A14

- **WHEN** 系统处于深色模式
- **THEN** 设置入口与对话框使用深色主题且文字可读
