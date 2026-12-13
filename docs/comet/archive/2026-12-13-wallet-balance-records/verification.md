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
- 完成时间: 2026-12-13T09:16:00.499Z
- 摘要: 14 项验收全部通过。首页余额按账号 Token 选择通道并在钱包页/记录页返回后刷新；积分入口可进入记录页；记录页账号卡片默认展开且可独立折叠；首页今日用水与用水历史完成 appToken/主 Token 灵活适配，仅主 Token 时显示设备登录提示且不发错误请求。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | 双 Token 账号在钱包页把 100 积分兑换为 0.10 元后返回首页，首页钱包余额显示与钱包页默认钱包一致的 0.10 元，无需重启或重新登录。 | home_page_ui_test 'returning from the wallet page refreshes balances'：初始 ¥9.90，模拟服务端兑换后的余额变化，返回首页后断言余额条显示 ¥0.10；首页在钱包页返回时调用 refreshBalances。 |
| A2 | passed | brief.md | 首页余额请求中，钱包 /acc/wallet/owner 使用 appToken、ApplicationType 1,1、VersionCode 3.1.9；积分 /acc/score/acc-score 使用主 Token、ApplicationType 1,5；不再使用活动 Token 且不带 ApplicationType 的旧通道。 | drink_api_service_bill_balance_test 显式 Token 用例：钱包请求 Authorization=[REDACTED],1、VersionCode=3.1.9；积分请求 Authorization=[REDACTED] Token、ApplicationType=1,5。 |
| A3 | passed | brief.md | 钱包响应包含多个 aw/eps 条目时，首页显示 parseWallets 第一项（aw 优先）的余额，与钱包页默认选中项一致；不再因缺少 eid 匹配显示 --。 | 显式 Token 钱包响应包含 aw 与 eps 多项，结果取 aw 的 12.5；首页与钱包页共用 parseWallets 的 aw 优先首项规则。 |
| A4 | passed | brief.md | 仅设备 Token 的账号，首页钱包、积分、今日用水均正常显示；积分与积分流水使用 appToken 加 ApplicationType 1,1；记录页积分、账单与用水历史页均正常。 | home_page_ui_test 'device-only account falls back to app token for score'：余额、账单、积分流水均使用 appToken，积分流水标记 appToken=true；usage_history_controller_test 仅设备 Token 用例通过。 |
| A5 | passed | brief.md | 仅主 Token 的账号，首页钱包显示 -- 且不发送钱包请求；今日用水显示占位且不发送账单请求；积分正常显示并可查看积分明细；用水历史页显示完成设备登录后可查看用水记录；记录页账单页签显示完成设备登录后可查看接水记录，积分部分正常。 | home_page_ui_test 'main-only account shows wallet placeholder and sends no bills'：钱包显示 --，usageBillPageCalls=0、scoreLogCalls=0；usage_history_page_test 显示完成设备登录提示且不发请求；记录页既有 'account without app token explains instead of empty bills' 通过。 |
| A6 | passed | brief.md | 点击首页积分区域（数值与现金等价文本所在区域）进入积分与消费记录页；从该页返回后首页余额与今日用水刷新。 | home_page_ui_test 'tapping the score area opens records and refreshes balances'：点击 homeScoreEntryKey 后进入 recordsPage，返回后 balanceCalls 增加。 |
| A7 | passed | brief.md | 记录页每个账号卡片右侧有折叠按钮且默认展开；点击后该账号的积分概览、页签与列表隐藏，按钮切换为展开态；再次点击恢复，期间不重新发起请求，已加载分页与每笔账单展开状态保持。 | score_records_page_test 折叠用例：每个账号有折叠按钮且默认展开；折叠后概览、页签与账单行隐藏；恢复后仍停留接水消费页签、账单保持展开，overviewCalls 与 billCalls 均未增加。 |
| A8 | passed | brief.md | 多账号时折叠一个账号不影响其他账号的展开状态与数据。 | 同一测试中折叠账号 a 后，账号 b 的页签与概览仍可见，overviewCalls 未变化。 |
| A9 | passed | brief.md | 从首页设置菜单进入钱包页或积分与消费记录页再返回，首页余额同步最新值；原有今日用水卡进入用水历史的入口保持可用。 | 钱包页返回测试断言余额刷新；设置菜单记录页与积分入口共用 refreshBalances/refreshUsageSummary；既有今日用水卡进入用水历史的测试继续通过。 |
| A10 | passed | brief.md | 未登录时首页余额区与今日用水隐藏且不发请求。 | 既有 'hides the section when logged out' 与 'usage history card is hidden when logged out' 测试通过；未登录分支不发余额或用水请求。 |
| A11 | passed | brief.md | 余额请求失败时保留上一次成功值；首次失败以 -- 占位，不弹错误。 | 既有 'a failed balance refresh keeps the previously shown values' 与 'shows placeholders while balances are unknown' 测试通过，保持旧值且首次失败显示 --。 |
| A12 | passed | brief.md | 既有记录页积分与账单分页、账单行展开、钱包充值兑换、多钱包选择不回归。 | fvm flutter test --no-pub 全套 553 项通过，包含记录页分页/账单展开、钱包充值兑换、多钱包选择等既有用例。 |
| A13 | passed | brief.md | fvm flutter analyze 无 issue。 | fvm flutter analyze 输出 No issues found! (ran in 1.9s)。 |
| A14 | passed | brief.md | fvm flutter test --no-pub 全部通过。 | fvm flutter test --no-pub 输出 All tests passed!，共 553 项。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 | 验收项 | 执行原因 |
| --- | --- | --- | --- | --- |
| fvm flutter analyze | passed | No issues found! (ran in 1.9s) | A13 | — |
| fvm flutter test --no-pub | passed | 553 项测试全部通过（All tests passed） | A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12, A14 | — |
| service token channel tests | passed | drink_api_service_bill_balance_test：显式 Token 时钱包用 appToken+1,1、积分用主 Token+1,5；仅设备 Token 积分回退 appToken；仅主 Token 不发钱包请求；账单/积分流水显式 Token 请求头。 | A2, A3, A4, A5 | — |
| home token and navigation tests | passed | home_page_ui_test token-aware balances and usage：双 Token/仅设备 Token/仅主 Token 通道选择、首页积分入口进入记录页、记录页与钱包页返回后刷新余额；钱包返回测试断言 ¥9.90 更新为 ¥0.10。 | A1, A2, A3, A4, A5, A6, A9 | — |
| records account collapse tests | passed | score_records_page_test：账号卡片默认展开，每个账号可独立折叠与恢复；恢复后仍停留在接水消费页签且账单保持展开，折叠期间不重新请求概览或账单。 | A7, A8 | — |
| usage history token tests | passed | usage_history_controller_test / usage_history_page_test：双 Token 与仅设备 Token 的账单/积分流水通道；仅主 Token 不发请求并显示完成设备登录提示。 | A4, A5, A12 | — |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- fvm flutter analyze: passed — No issues found! (ran in 2.6s)
- fvm flutter test --no-pub: passed — 553 项测试全部通过（All tests passed）
- service token channel tests: passed — drink_api_service_bill_balance_test：显式 Token 时钱包用 appToken+1,1、积分用主 Token+1,5；仅设备 Token 积分回退 appToken；仅主 Token 不发钱包请求；账单/积分流水显式 Token 请求头。
- home token and navigation tests: passed — home_page_ui_test token-aware balances and usage：双 Token/仅设备 Token/仅主 Token 通道选择、首页积分入口进入记录页、记录页与钱包页返回后刷新余额。
- records account collapse tests: passed — score_records_page_test：账号卡片默认展开，每个账号可独立折叠与恢复，折叠期间不重新请求概览。
- usage history token tests: passed — usage_history_controller_test / usage_history_page_test：双 Token 与仅设备 Token 的账单/积分流水通道；仅主 Token 不发请求并显示完成设备登录提示。
- 已知限制: 未在真机执行真实钱包兑换并返回首页的端到端验证；自动化覆盖了返回钱包页后的余额刷新调用、钱包首项解析与请求头选择。
- 已知限制: 未使用真实账号验证服务端多钱包响应；首页钱包解析与钱包页共用 parseWallets 首项规则，并用测试 fixture 覆盖。

## 阻塞项

_无。_

## 风险与跳过的工作

- 未在真机执行真实钱包兑换并返回首页的端到端验证；自动化覆盖了返回钱包页后的余额刷新、钱包首项解析与请求头选择，服务端余额变化用测试序列模拟。
- 未使用真实账号验证服务端多钱包响应；首页钱包解析与钱包页共用 parseWallets 首项规则，并用测试 fixture 覆盖。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 14 项验收全部通过。首页余额按账号 Token 选择通道并在钱包页/记录页返回后刷新；积分入口可进入记录页；记录页账号卡片默认展开且可独立折叠；首页今日用水与用水历史完成 appToken/主 Token 灵活适配，仅主 Token 时显示设备登录提示且不发错误请求。 | 2026-12-13T09:16:00.499Z |



## 结论

14 项验收全部通过。首页余额按账号 Token 选择通道并在钱包页/记录页返回后刷新；积分入口可进入记录页；记录页账号卡片默认展开且可独立折叠；首页今日用水与用水历史完成 appToken/主 Token 灵活适配，仅主 Token 时显示设备登录提示且不发错误请求。
