---
generated_from_state_version: 11
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 2
- 验证器尝试次数: 1
- 完成时间: 2026-12-13T07:17:58.614Z
- 摘要: 28/28 验收项通过；A22 已补齐钱包返回后刷新消费记录与首页今日用水，并新增记录页返回刷新测试；全量 507 测试、分析器与 arm64 debug 构建通过。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | A1 首页入口：已登录且成功取得第一页账单与积分流水时，首页显示“今日用水”卡（今日花费与当前估算水量），点击进入用水历史页；查询失败或未加载时以 `--` 占位，不弹错误。 | home_page_ui_test「shows today usage and opens the history page」「uses a placeholder instead of zero when the page fails」通过；HomeController._loadUsageSummary 仅在登录后请求账单与积分流水。 |
| A2 | passed | brief.md | A2 未登录：首页隐藏用水卡；历史页显示登录提示，且不发送账单或积分流水请求。 | home_page_ui_test「is hidden when logged out and sends no usage requests」与 usage_history_page_test「logged out shows a prompt and sends no requests」通过。 |
| A3 | passed | brief.md | A3 记录列表：只展示 `type=91`、`status=3`、`cata=6`（缺失兼容）的已完成饮水账单，最新在前、按 `id` 去重；每条显示设备名、时间、总花费与估算水量（估算开启时）。 | water_usage_test 覆盖 91/3/6 过滤、倒序、按 id 去重与无时间过滤；usage_history_page_test「renders summary, records and score composition」通过。 |
| A4 | passed | brief.md | A4 费用合并：总花费 = 钱包实付 + 积分抵扣（1000 积分 = ¥1）；有积分抵扣时显示构成；无积分记录按钱包实付；积分流水失败时仍展示记录并注明仅含钱包支付；钱包实付为零的积分全额抵扣账单总额正确。 | mergeWaterUsageRecords 合并 type=107/data.sn 积分；usage_history_controller_test「merges score deduction...」「keeps records and marks partial cost when score logs fail」及页面测试通过。 |
| A5 | passed | brief.md | A5 汇总：今日/本月/本年按已加载记录与本地时区计算，翻页或刷新后更新；无记录显示 `¥0.00` 与 `0 ml`；未加载或失败以 `--` 占位；页面标注统计范围。 | usage_history_controller/page 测试覆盖今日/本月/本年、空记录 ¥0.00/0 ml、未加载 --；汇总按本地时间边界。 |
| A6 | passed | brief.md | A6 分页：每页 20 条；加载更多按 `id` 去重追加；末页隐藏；加载更多失败保留已有记录并可重试。 | usage_history_controller_test「load more appends new bills and dedupes repeated ids」「load more failure keeps loaded records and exposes retry」及页面末页隐藏测试通过。 |
| A7 | passed | brief.md | A7 状态：空态、首次加载失败的重试、刷新失败保留数据；失败不得渲染成“暂无记录”。 | usage_history_controller_test「initial failure sets an error instead of an empty state」与页面「initial failure offers retry instead of an empty state」通过。 |
| A8 | passed | brief.md | A8 刷新：下拉刷新重新加载第一页并替换记录与汇总；刷新失败保留已有数据。 | usage_history_controller_test「refresh replaces records; failure keeps them」与页面「refresh failure keeps data and shows a prompt」通过。 |
| A9 | passed | brief.md | A9 账号隔离：切换账号后旧账号在途响应不得写回；历史页只展示当前账号数据。 | usage_history_controller_test「discards a stale response after switching accounts」「clears old account records...」通过。 |
| A10 | passed | brief.md | A10 时间：秒与毫秒时间戳均可解析；今日/本月/本年按本地日期划分；无有效时间的账单不进入列表。 | water_usage_test 验证秒/毫秒时间戳等价；summarizeWaterUsage 按本地日期划分；无有效时间记录被过滤。 |
| A11 | passed | brief.md | A11 估算换算：按当前设置比例换算（默认 ¥0.16 ↔ 500 ml），不足 1000 ml 四舍五入到 10 ml，达到 1000 ml 用 L 保留一位小数；估算关闭时不显示水量；页面注明为估算值。 | water_estimate_test 验证 0.16↔500ml、L 格式、0ml；usage/settings 页面测试验证关闭估算不显示水量且金额不变。 |
| A12 | passed | brief.md | A12 布局：首页卡、汇总卡、记录项与设置入口在深色、紧凑布局和大字号下不溢出。 | usage_history_page_test 在 320×640、2.0 字号、深色下无溢出；首页紧凑布局测试覆盖 320×568、1.3 字号。 |
| A13 | passed | brief.md | A13 记录页入口与分组：登录后可从首页设置弹层或账号相关入口打开“积分与消费记录”页；按本地账号并列展示；顶部显示已获取账号数与可用积分合计；无账号时显示空态且不请求。 | score_records_page_test 验证账号卡与顶部合计；score_records_controller_test「no local accounts sends no requests」；页面 _buildEmpty 为空态且不请求。 |
| A14 | passed | brief.md | A14 积分概览与明细：每账号显示可用/累计积分与现金等值（1000 积分 = ¥1）；积分流水按收入/支出显示符号、标题与时间；收入/支出判断符合已核验规则；空记录、加载中与查询失败分开呈现，失败不显示为零。 | score_records_test 解析 validScore/totalScore 与收支方向；score_records_controller_test「score failure is unavailable, not zero」；页面区分加载/空/失败。 |
| A15 | passed | brief.md | A15 接水消费记录：无应用 Token 的账号提示“完成设备登录后可查看接水记录”且不请求、不伪造空态；有应用 Token 的账号只展示已完成饮水账单，时间倒序、按 `id` 去重，显示设备名、时间与总花费。 | score_records_controller/page 测试验证 app Token 才请求账单、无 app Token 提示且不伪造空态、只保留已完成饮水账单。 |
| A16 | passed | brief.md | A16 支付构成：展开时请求账单详情并校验 `id/type/cata/status`；展示总花费、礼品金、其他金额与积分抵扣（仅 `promo.type=4` 的 `discount`）；列表 `payment=0` 但详情有积分抵扣时总额正确；金额异常显示错误并可重试。 | parsePaymentBreakdown 测试覆盖礼品金/其他金额/积分抵扣、缺失 payment/discount 默认 0、异常金额报错；记录页自动补齐明细后直接显示 ¥0.32，展开仍可重试。 |
| A17 | passed | brief.md | A17 记录分页与账号统计：每页 20 条，加载更多去重追加、末页隐藏；每账号按已加载记录显示今日/本月/本年花费与估算水量，并标注“仅统计已加载记录”；未加载时以 `--` 占位。 | score_records_controller_test 覆盖 20 条分页、去重、末页与汇总；汇总仅在全部已加载账单取得明细时计算，否则页面显示 --。 |
| A18 | passed | brief.md | A18 记录页隔离与可读性：切换账号丢弃旧响应；加载中、空、失败、Token 失效、缺少应用 Token 状态明确；深色/紧凑/大字号不溢出。 | score_records_controller_test「account switch discards stale responses」；页面区分加载/空/失败/Token 失效/缺少 app Token；紧凑深色大字号测试无溢出。 |
| A19 | passed | brief.md | A19 钱包入口与前置：从记录页或首页设置弹层进入“钱包与充值”；无应用 Token 时提示需要用水登录并提供前往账号管理，且不发送资金请求；有应用 Token 时加载钱包与可用积分。 | wallet_controller_test「missing app token sends no requests」与 wallet_page_test「missing app token explains and offers account management」通过；页面显示当前账号名。 |
| A20 | passed | brief.md | A20 钱包与产品：解析 `data.aw` 与 `data.eps[]`，显示钱包名称与余额并可选择；产品显示名称、现价、原价（若有）与描述并去重；空产品显示明确空态，网络失败显示失败与重试。 | wallet_test 验证 aw/eps、余额回退、去重与产品去重；wallet_page_test 展示钱包/产品/积分；空产品文案与充值按钮禁用由 selectedProduct 控制。 |
| A21 | passed | brief.md | A21 充值下单与支付：确认后创建一次订单并拉起支付宝；Android 结果码 9000/8000/6004/6001/其他分别给出成功/处理中/取消/失败文案；iOS 使用 `alipays://` 跳转，未安装时提示，跳转后提示结果待确认；进行中禁止重复下单。 | alipay_service_test 覆盖 9000/8000/6004/6001/其他；wallet_controller_test 覆盖单次下单、重复点击、取消保留待确认；Android arm64 APK 构建成功；iOS alipays:// 代码与 Info.plist 校验通过。 |
| A22 | passed | brief.md | A22 充值核对：支付成功或处理中后可查询订单；`status=3` 提示已付款并刷新钱包、积分与记录；4/9 提示失败/取消；其他或查询失败提示待确认并保留查询入口，提醒不要重复充值。 | status=3 时 wallet_controller 已清除待确认并刷新钱包与积分；记录页 recordsWalletKey 返回后 await Get.to(WalletPage) 再重新 load，新增测试「returning from wallet reloads account records」验证返回后再次请求 app-a 账单；首页 settingsRecordsKey/settingsWalletKey 返回后调用 refreshUsageSummary，消费记录与今日用水同步刷新。 |
| A23 | passed | brief.md | A23 iOS 充值：通过支付宝 URL Scheme 跳转，不在客户端认定支付成功；用户返回应用后可手动查询结果。 | AlipayService iOS 分支构造 alipays://platformapi/startapp?appId=20000125&orderSuffix=...，跳转成功仅返回处理中，不认定成功；Info.plist 已声明 alipays/alipay。 |
| A24 | passed | brief.md | A24 积分兑换：显示可用积分（`data.score`）；档位固定 100/1000；份数为 1..可用/档位；合计为档位×份数；非法或不足不可提交；只提交一次，进行中禁止重复。 | wallet_test 验证 100/1000 档位、份数边界与请求体；wallet_controller_test 覆盖有效提交、超限不提交、积分失败阻止兑换。 |
| A25 | passed | brief.md | A25 兑换核对：返回 `data.sn` 后核对 `data.bill.id` 与 `status`；只有 `status=3` 提示兑换完成与目标钱包；缺失/不匹配/非 3 时提示待确认并提醒勿重复；完成或核对后刷新钱包与积分。 | wallet_controller_test 覆盖 status=3 完成、缺失/非 3 待确认、业务失败不重复提交；核对后始终刷新钱包与积分。 |
| A26 | passed | brief.md | A26 估算设置：用水历史页右上角打开设置；包含显示开关、金额与水量输入、恢复默认、说明；非法输入不可保存；关闭估算后各界面不显示水量但金额不变；深色/紧凑/键盘下可用。 | water_estimate_settings_test 覆盖入口预填、非法输入禁用保存、恢复默认、关闭显示、深色紧凑；重置只恢复比例不改变可见性。 |
| A27 | passed | brief.md | A27 估算应用：首页、历史汇总与记录、记录页账号统计、接水完成提示均按当前比例显示水量；修改比例后历史同步重算；实际消费金额不变；零费用不显示水量。 | home_usage_estimate_test、usage/settings 页面测试验证首页/历史/记录页按比例展示；home_page_ui_test 新增完成提示显示「水量约 3.1 L」与关闭估算不显示水量的断言。 |
| A28 | passed | brief.md | A28 设置默认与持久化：默认 `visible=true`、`0.16`、`500`；修改后重启仍生效；设置损坏时回退默认；恢复默认回到 0.16/500。 | water_estimate_test 覆盖默认值、持久化重载、损坏回退与不可计算比例回退；设置页恢复默认回到 0.16/500。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 | 验收项 | 执行原因 |
| --- | --- | --- | --- | --- |
| flutter analyze | passed | fvm flutter analyze 退出码 0；仅 1 条既有 info（drink_api_signer.dart:107）。 | A1, A3, A10, A11, A13, A16, A21, A24, A26, A27, A28 | 复用 Builder 实际结果 |
| flutter test | passed | fvm flutter test --no-pub：507 tests passed；新增记录页返回钱包后重新加载账单的测试。 | A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12, A13, A14, A15, A16, A17, A18, A19, A20, A21, A23, A24, A25, A26, A27, A28 | 复用 Builder 实际结果 |
| android debug build (arm64) | passed | ✓ Built build/app/outputs/flutter-apk/app-debug.apk。 | A21, A23 | 复用 Builder 实际结果 |
| ios Info.plist lint | passed | plutil -lint 通过，LSApplicationQueriesSchemes 含 alipays/alipay。 | A21, A23 | 复用 Builder 实际结果 |
| android merged manifest | passed | 支付宝 AAR 的包可见性查询与 activity 已合并。 | A21 | 复用 Builder 实际结果 |
| code review | passed | 此前 medium 审查 8 项已修复；A22 返回刷新已补齐并新增测试。 | A13, A14, A15, A16, A17, A18, A19, A20, A21, A22, A24, A25, A26, A28 | 复用 Builder 实际结果 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- flutter analyze: passed — fvm flutter analyze 退出码 0；仅 1 条既有 info：lib/core/services/drink_api_signer.dart:107 constant_identifier_names。
- flutter test: passed — fvm flutter test --no-pub：507 tests passed；新增记录页「returning from wallet reloads account records」验证返回后重新请求 app-a 账单。
- android debug build (arm64): passed — fvm flutter build apk --debug --target-platform android-arm64：✓ Built build/app/outputs/flutter-apk/app-debug.apk。
- ios Info.plist lint: passed — plutil -lint ios/Runner/Info.plist 通过；LSApplicationQueriesSchemes 含 alipays、alipay。
- android merged manifest: passed — 检查 merged_manifest 产物，支付宝 AAR 的包可见性查询与 activity 已合并。
- git diff check: passed — git diff --check 退出码 0。
- code review: passed — 此前 medium 审查 8 项已修复；本次 A22 返回刷新已补测试。
- 已知限制: 未在真机上实际拉起支付宝完成支付，也未验证 iOS alipays:// 跳转；接入由单元测试和 Android 构建覆盖。
- 已知限制: 未使用真实账号连接线上服务验证钱包、充值、兑换；接口解析与状态机由 fixture 测试覆盖。
- 已知限制: 本机未构建 iOS 包（无签名环境），仅校验 Info.plist 与 Dart 代码。
- 已知限制: 按用户偏好，真机视觉与交互验收待用户执行。

## 阻塞项

_无。_

## 风险与跳过的工作

- 未在真机实际拉起支付宝支付或验证 iOS alipays:// 跳转；仅由单元测试、Android 构建与代码检查覆盖。
- 未连接线上真实账号验证钱包/充值/兑换；接口解析与状态机由 fixture 覆盖。
- 本机未构建 iOS 包，仅校验 Info.plist 与 Dart 代码。
- 按用户偏好，真机视觉与交互验收待用户执行。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | fail | A22 | 27 项通过；A22 发现实现遗漏：充值 status=3 后钱包与积分已刷新，但返回记录页/首页时未刷新消费记录。 | 2026-12-13T07:15:53.757Z |
| 1 | 2 | 1 | pass | — | 28/28 验收项通过；A22 已补齐钱包返回后刷新消费记录与首页今日用水，并新增记录页返回刷新测试；全量 507 测试、分析器与 arm64 debug 构建通过。 | 2026-12-13T07:17:58.614Z |



## 结论

28/28 验收项通过；A22 已补齐钱包返回后刷新消费记录与首页今日用水，并新增记录页返回刷新测试；全量 507 测试、分析器与 arm64 debug 构建通过。
