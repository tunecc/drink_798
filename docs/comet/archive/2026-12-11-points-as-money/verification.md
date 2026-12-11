---
generated_from_state_version: 8
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-11T17:52:34.170Z
- 摘要: 首页积分列在点数下方显示按 1000:1 换算的 ≈¥ 金额等值；实现范围与原始请求一致，10 项验收全部通过。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | specs/account-balance/spec.md | 登录且钱包与积分查询都成功时，余额条显示钱包余额 ¥x.xx、积分点数及其现金等值，并保持现有两列布局。 | home_page.dart 的余额条仍是 wallet + score 两列；测试 shows wallet and score balances when logged in 与 shows the score value as money next to the points 均通过。 |
| A2 | passed | specs/account-balance/spec.md | 未登录时首页不显示余额条，也不发送钱包或积分请求。 | home_controller.dart 在 isLoggedIn() 为 false 时清空并 return，未调用 accountBalance()；测试 hides the section when logged out 断言余额条不渲染。 |
| A3 | passed | specs/account-balance/spec.md | 已登录时钱包或积分查询失败/响应无法解析时，失败侧显示 -- 占位，不弹错误对话框，首页其余功能正常。 | 测试 shows placeholders while balances are unknown 断言两列 -- 且无 ≈¥；钱包与积分单元格各自按 null 独立占位，不弹错误框。 |
| A4 | passed | specs/account-balance/spec.md | 可用积分为 2380 时，积分列显示 2380 并显示 ≈¥2.38。 | 测试 shows the score value as money next to the points 断言 2380 与 ≈¥2.38 同时出现在余额条内。 |
| A5 | passed | specs/account-balance/spec.md | 可用积分为 0 时，积分列显示 0 和 ≈¥0.00，且该列不隐藏。 | 测试 shows a zero score with its zero money value 断言 0 与 ≈¥0.00 同时出现，积分列未隐藏。 |
| A6 | passed | specs/account-balance/spec.md | 积分未知时，积分列只显示 --，不显示 ≈¥ 金额，钱包列保持自身状态。 | score 为 null 时 caption 为 null，只渲染 --；shows placeholders while balances are unknown 断言无任何 ≈¥ 文本。 |
| A7 | passed | specs/account-balance/spec.md | 可用积分为 999 时，金额等值显示 ≈¥1.00。 | 单元测试 rounds to the nearest cent 断言 formatScoreMoney(999) == ≈¥1.00。 |
| A8 | passed | specs/account-balance/spec.md | 深色模式或紧凑布局下，积分点数与金额等值都可读且不溢出，并遵循首页现有文字层级与对比度。 | keeps the score money readable in a compact layout 在 320x568、1.3 倍字号下通过且无溢出；深色测试与首页既有对比度测试全部通过；金额行复用 inkSecondary 文字角色。 |
| A9 | passed | specs/account-balance/spec.md | 一次用水会话结算完成并上报账单后，钱包余额、积分点数与积分金额等值都刷新为服务端状态。 | manual settle reports consumption with the score breakdown 断言结算后 controller 的 scoreBalance 从 100 刷新为 60；余额条由 Obx 绑定同一值，金额行用同一 formatter 派生。 |
| A10 | passed | specs/account-balance/spec.md | 结算后的余额刷新失败时，保留之前展示的值，不弹错误对话框。 | a failed balance refresh keeps the previously shown values 断言刷新失败后 wallet 9.9 与 score 100 保留，未被清成占位符。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 |
| --- | --- | --- |
| fvm flutter analyze | passed | 无 error/warning；仅剩既有 LOGIN_SALT 命名 info（lib/core/services/drink_api_signer.dart，本次未改）。 |
| fvm flutter test | passed | 全量 300 项通过，0 失败（构建后未再改实现）。 |
| fvm flutter test test/core/utils/score_money_test.dart test/features/home/home_page_ui_test.dart | passed | 验收时复跑：109 项通过（格式化 5 项 + 首页 104 项）。 |
| git diff --check | passed | 无空白错误；实现改动仅 home_page.dart 与新增 score_money.dart。 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- fvm flutter analyze: passed — 无 error/warning；仅剩既有 LOGIN_SALT 命名 info（lib/core/services/drink_api_signer.dart，本次未改）。
- fvm flutter test: passed — 全量 300 项通过，0 失败。
- fvm flutter test test/core/utils/score_money_test.dart: passed — 5 项通过：1000→≈¥1.00、2380→≈¥2.38、0→≈¥0.00、999→≈¥1.00、100→≈¥0.10。
- fvm flutter test test/features/home/home_page_ui_test.dart: passed — 104 项通过，含金额等值、0 积分、未知值、深色、紧凑布局及结算后刷新/刷新失败用例。
- 已知限制: 换算比例固定为 1000 积分 = ¥1.00（与 life-798、ilife798 一致），未接服务端动态比例。
- 已知限制: 未做真机或实网 UI 目测，验收基于 Flutter widget 测试。

## 阻塞项

_无。_

## 风险与跳过的工作

- 换算比例固定 1000 积分 = ¥1.00（与 life-798、ilife798 一致），若服务端实际比例变化需要另开 change。
- 未做真机或实网 UI 目测；深色/紧凑布局由 widget 测试覆盖。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 首页积分列在点数下方显示按 1000:1 换算的 ≈¥ 金额等值；实现范围与原始请求一致，10 项验收全部通过。 | 2026-12-11T17:52:34.170Z |



## 结论

首页积分列在点数下方显示按 1000:1 换算的 ≈¥ 金额等值；实现范围与原始请求一致，10 项验收全部通过。
