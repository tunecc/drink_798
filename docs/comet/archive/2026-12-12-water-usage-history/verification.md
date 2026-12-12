---
generated_from_state_version: 16
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-12T03:29:24.735Z
- 摘要: A1–A12 全部通过：首页入口与失败占位、未登录零请求、饮水账单过滤与倒序、积分抵扣合并与降级、已加载记录汇总、分页去重与末页、显式空/失败/重试状态、下拉刷新、账号切换隔离、时间解析、水量换算与紧凑/深色布局均有实现与通过的自动化测试；全量 348 tests passed，analyze 无新增问题。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | A1 首页入口：已登录且数据加载成功时，首页显示“今日用水”卡，含今日花费 `¥x.xx` 与估算水量；点击卡片打开用水历史页。 | home_page.dart `_buildUsageCard` 在 usageSummaryVisible 时渲染今日花费与估算水量，点击 Get.to(UsageHistoryPage)；测试 home_page_ui_test.dart:3552 断言 ¥0.32/估算 1.0 L 且点击进入历史页，3611 断言首屏失败用 -- 占位而非 ¥0.00。 |
| A2 | passed | brief.md | A2 未登录：首页不显示用水卡；历史页显示登录提示，且不发送账单或积分流水请求。 | 首页 _loadUsageSummary 先 isLoggedIn，未登录隐藏卡片并清空；历史页 load() 在账单/积分请求前判断未登录，置 loggedOut 并清空数据。测试 controller:84、page:131、home:3599 均断言零请求与登录提示。 |
| A3 | passed | brief.md | A3 记录列表：只展示 `type=91`、`status=3`、`cata=6`（缺失时兼容）的已完成饮水账单，最新在前；每条包含设备名、日期时间、总花费与估算水量。 | water_usage.dart parseWaterBillEntry 只接受 type=91/status=3/cata=6（cata 缺失兼容）、要求有效账单 ID 与时间，parseWaterBillPage 按时间倒序并按 id 去重；记录项渲染设备名、yyyy-MM-dd HH:mm、总花费与估算水量。models 测试 42/53/58/72、page 测试 50 通过。 |
| A4 | passed | brief.md | A4 费用合并：总花费 = 钱包实付 + 积分抵扣（1000 积分 = ¥1.00），有积分抵扣时显示构成；无积分记录时按钱包实付；积分流水失败时仍显示记录并标明费用仅含钱包支付。 | scoreSpendByBillId 只取 type=107 的 data.spend 并用 data.sn 对齐账单；mergeWaterUsageRecords 计算 total=wallet+积分点数（1 积分=1 毫元），无积分记录回退钱包实付；积分流水为 null 时 scoreUnavailable=true，页面显示“费用仅含钱包支付”。models 86-148、controller:56、page:180 通过。 |
| A5 | passed | brief.md | A5 汇总：今日/本月/本年汇总按本地时区从已加载记录计算，翻页或刷新后更新；加载成功且无记录时显示 `¥0.00` 与 `0 ml`；界面注明统计范围。 | summarizeWaterUsage 用本地 DateTime 的 year/month/day 从当前已加载 records 汇总，load/loadMore/refresh 后均 _rebuild 更新；空记录得到零桶，页面显示 ¥0.00、0 ml 并注明“仅统计已加载的 N 条记录；按本地日期划分”。models 173-202、controller 22/99/140、page 99 通过。 |
| A6 | passed | brief.md | A6 分页：每页 20 条；加载更多按 `id` 去重并追加；末页隐藏加载更多；加载更多失败保留已有记录并可重试。 | billListPage 固定 size=20 并返回 hasMore；controller 用 `_bills.putIfAbsent` 按 id 去重追加，末页 hasMore=false；loadMore 失败保留已加载记录并置 loadMoreError，页面提供“重试加载更多”。service 235/249、controller 99/121、page 143/160 通过。 |
| A7 | passed | brief.md | A7 状态：无记录显示空态；首次加载失败显示重试入口；失败不得渲染成“暂无记录”。 | billsPage 为 null 且无记录时置 initialError；页面显示失败原因、重试按钮及“这不是‘暂无记录’”，不渲染空态。controller:72、page:112 通过。 |
| A8 | passed | brief.md | A8 刷新：下拉刷新重新加载第一页并替换记录与汇总；刷新失败保留已有数据并提示。 | 页面 RefreshIndicator 调用 refreshData：成功替换第一页记录与积分并重建汇总；失败时保留已有记录并置 refreshError，页面顶部横幅提示。controller:140、page:195 通过。 |
| A9 | passed | brief.md | A9 账号隔离：切换账号后，旧账号在途响应不得写入；历史页只展示当前账号的数据。 | controller 每次请求携带 generation + sessionEpoch + currentAccountId，_stale 丢弃旧响应；跨次加载切换账号时 _resetIfSessionChanged 先清空旧账号数据。首页 _loadUsageSummary 同样用 _sessionChanged 校验。controller 162/199/230 通过；切换账号时 AppController 删除并重建 HomeController。 |
| A10 | passed | brief.md | A10 时间：秒与毫秒时间戳都可正确解析；今日/本月/本年按本地日期划分；无有效时间的账单不进入列表。 | _occurredAtOf 对 raw<1e10 按秒乘 1000，否则按毫秒；raw<=0 或缺失返回 null，账单不入列表；汇总按本地日期边界。models 65/173/191 通过。 |
| A11 | passed | brief.md | A11 水量换算：固定 ¥0.16 ↔ 500 ml；不足 1000 ml 取整到 10 ml，达到 1000 ml 以 L 展示并保留一位小数；页面注明为估算且不区分设备。 | waterMillilitresForMilli = milli×25/8（¥0.16→500 ml，¥1.00→3125→3.1 L）；formatUsageWater 不足 1 L 取整到 10 ml，达到 1 L 以 L 保留一位小数；页面注明“估算值，不区分设备（按 ¥0.16 ≈ 500 ml 换算）”。models 214-229、page:50、home:3589 通过。 |
| A12 | passed | brief.md | A12 布局：首页卡、汇总卡与记录项在深色模式、紧凑布局和大字号下不溢出；新增文字对比度符合首页现有下限。 | 首页卡紧凑模式压成单行、排序模式隐藏以免拖拽列表溢出；历史页汇总卡在文字缩放 >1.21 或宽度 <340 时纵向堆叠，记录项用 Wrap；page:212 在深色/320×568/1.3 倍字号下无溢出，首页既有紧凑与大字号用例在卡片存在时通过。新增文字复用首页 p.ink/p.inkSecondary/brandInk 与主题 onSurfaceVariant。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 | 验收项 | 执行原因 |
| --- | --- | --- | --- | --- |
| fvm flutter test test/core/models/water_usage_test.dart | passed | Verify 重跑：19 tests passed。覆盖 type/status/cata 过滤与 cata 缺失兼容、无效时间剔除、秒/毫秒时间戳、倒序与 id 去重、积分流水按 data.sn 对齐与去重求和、合并、今日/本月/本年汇总、水量换算与格式化。 | A3, A4, A5, A6, A10, A11 | — |
| fvm flutter test test/core/services/drink_api_service_bill_balance_test.dart | passed | Verify 重跑：billListPage 请求 page/size=20、data 原始数组解析与 hasMore、满 20 条 hasMore、包裹结构兼容、billList 返回真实记录、scoreLogList 参数与解析、失败返回 null；本次 4 个文件合计 59 tests passed。 | A3, A6 | — |
| fvm flutter test test/features/usage/usage_history_controller_test.dart | passed | Verify 重跑：10 tests passed。加载合并与汇总、积分失败降级、首次加载失败、未登录零请求、加载更多追加去重、加载更多失败保留、刷新替换与失败保留、切换账号丢弃在途响应、跨次加载切换账号清空旧数据、新账号失败不保留旧记录。 | A2, A4, A5, A6, A7, A8, A9 | — |
| fvm flutter test test/features/usage/usage_history_page_test.dart | passed | Verify 重跑：9 widget tests passed。汇总/记录/费用构成、空态 ¥0.00 与 0 ml、首次失败重试、未登录提示且零请求、加载更多与末页隐藏、加载更多失败重试、积分失败仅钱包提示、深色/紧凑/大字号无溢出。 | A2, A3, A4, A5, A6, A7, A8, A12 | — |
| fvm flutter test test/features/home/home_page_ui_test.dart | passed | 全量套件中包含首页 107 tests：今日用水卡数值与点击进入历史页、未登录隐藏且零用水请求、第一页失败显示 -- 占位；既有紧凑/大字号/深色布局用例在卡片存在时无溢出。 | A1, A2, A12 | — |
| fvm flutter test | passed | Verify 本次完整重跑：348 tests passed（All tests passed!）。 | A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12 | — |
| fvm flutter analyze | passed | Verify 本次重跑：仅 1 条既有 info（lib/core/services/drink_api_signer.dart:107 constant_identifier_names LOGIN_SALT），无 error/warning。 | — | — |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- fvm flutter test test/core/models/water_usage_test.dart: passed — 19 tests passed：type/status/cata 过滤与 cata 缺失兼容、无效时间剔除、秒/毫秒时间戳、倒序与 id 去重、积分流水按 data.sn 对齐与去重求和、合并、今日/本月/本年汇总、水量换算与格式化。
- fvm flutter test test/core/services/drink_api_service_bill_balance_test.dart: passed — 7 tests passed：billListPage 请求 page/size=20、data 为原始数组时解析与 hasMore、满 20 条 hasMore、包裹结构兼容、billList 返回真实记录、scoreLogList 参数与解析、两者失败返回 null。
- fvm flutter test test/features/usage/usage_history_controller_test.dart: passed — 10 tests passed：加载合并与汇总、积分失败降级、首次加载失败、未登录不发请求、加载更多追加去重、加载更多失败保留、刷新替换与失败保留、切换账号丢弃在途响应、跨次加载切换账号清空旧数据、新账号失败不保留旧记录。
- fvm flutter test test/features/usage/usage_history_page_test.dart: passed — 9 widget tests passed：汇总与记录渲染、费用构成、空态 ¥0.00/0 ml、首次失败重试、未登录提示且零请求、加载更多与末页隐藏、加载更多失败重试、积分失败标注仅钱包、深色/紧凑/大字号无溢出。
- fvm flutter test test/features/home/home_page_ui_test.dart: passed — 首页测试套件 107 tests passed，新增用例覆盖：今日用水卡数值与点击进入历史页、未登录隐藏且零用水请求、第一页失败显示 -- 占位。
- fvm flutter test: passed — 全量 348 tests passed（本工作目录运行，All tests passed!）。
- fvm flutter analyze: passed — 仅 1 条既有 info：lib/core/services/drink_api_signer.dart:107 constant_identifier_names (LOGIN_SALT)；无 error/warning。
- 已知限制: 水量按固定比例 ¥0.16 ≈ 500 ml 估算，不区分设备；今日/本月/本年汇总仅统计已加载的记录，界面已注明。
- 已知限制: 首页今日用水卡只读取第一页（20 条）账单与积分流水用于当日汇总，不额外翻页。
- 已知限制: 布局仅在 widget 测试中覆盖深色、紧凑与大字号；尚未在真机上做人工视觉确认。

## 阻塞项

_无。_

## 风险与跳过的工作

- 历史页首次加载与首次失败使用整页 loading/error 状态，没有在汇总卡内显示 -- 占位；未提前显示零值，但与 Spec 中“尚未加载时汇总占位为 --”的字面写法有差异。
- 服务端 token 过期（-99）在用水接口中表现为加载失败并可重试，不会自动跳转登录/账号检测；A2 覆盖的本地未登录路径已满足，且不会展示其他账号数据。
- 首页“今日用水”卡只读取第一页 20 条记录计算当日值；完整汇总在历史页随分页更新，已在界面注明统计范围。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | A1–A12 全部通过：首页入口与失败占位、未登录零请求、饮水账单过滤与倒序、积分抵扣合并与降级、已加载记录汇总、分页去重与末页、显式空/失败/重试状态、下拉刷新、账号切换隔离、时间解析、水量换算与紧凑/深色布局均有实现与通过的自动化测试；全量 348 tests passed，analyze 无新增问题。 | 2026-12-12T03:29:24.735Z |



## 结论

A1–A12 全部通过：首页入口与失败占位、未登录零请求、饮水账单过滤与倒序、积分抵扣合并与降级、已加载记录汇总、分页去重与末页、显式空/失败/重试状态、下拉刷新、账号切换隔离、时间解析、水量换算与紧凑/深色布局均有实现与通过的自动化测试；全量 348 tests passed，analyze 无新增问题。
