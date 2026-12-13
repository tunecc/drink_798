# 目标

把 life-798（WaterWidget）已经验证过的账户资金与消费能力补齐到 drink_798 Flutter 应用：各账号的积分与消费记录、钱包充值、积分兑换、预估水量设置，并让消费统计覆盖多账号。只做客户端呈现与操作编排，不改变服务端计费、结算级联或积分规则。

# 需求来源与覆盖边界

用户指定的需求来源：

- `/Users/tune/Downloads/drink/life-798`（主要来源，Android 参考实现）
- `/Users/tune/Downloads/drink/ilife798`（交叉参考，用于确认多账号积分/账单页与支付宝平台差异）

覆盖边界：两个项目中与用户列出的五类功能直接相关的实现与文档：

1. 消费统计（今日/本月/本年、估算水量、按账号查看）；
2. 各个账号的积分与消费记录；
3. 钱包充值（钱包列表、充值产品、下单、支付宝、订单核对）；
4. 积分兑换（积分兑换到钱包并核对账单）；
5. 预估水量设置（显示开关与金额/水量比例）。

范围外内容（积分任务、签到、桌面小部件、主题、自动更新等）不属于本次需求来源，不逐条覆盖；若其中内容会改变上述功能的正确性，再纳入。

## Source coverage

| 来源条目与位置 | 读取状态 | 需要保留的内容 | Spec 位置 | 验收 ID | 覆盖状态 | 理由或替代关系 |
| --- | --- | --- | --- | --- | --- | --- |
| S1 life-798 `README.md` 功能列表 | complete | 多账户、钱包充值、用水消费统计、按账号翻页查看消费记录、可隐藏/自定义预估水量比例 | `specs/score-records`、`specs/wallet`、`specs/water-estimate`、`specs/water-usage` | A1、A11、A13、A19、A26 | covered | 需求总览，具体行为以下列实现为准 |
| S2 life-798 `ScoreActivity.kt` | complete | 按账号列出积分概览；积分明细与接水消费两个视图；积分记录取前 20 条展示；接水账单按账号分页加载（每页 20），只显示 `type=91/cata=6/status=3`；账单金额按需逐条拉详情；有应用 Token 才加载账单 | `specs/score-records` | A13–A18 | covered | 各账号积分与消费记录的主行为 |
| S3 life-798 `ui/ScoreDashboardScreen.kt` | complete | 顶部积分概览（已获取账号的可用积分合计、x/y 账号已获取）；按账号卡片展示可用/累计积分与积分收支；消费视图按账号展示账单、总花费与支付构成；加载更多与展开支付明细 | `specs/score-records` | A13–A18 | covered | 记录页信息结构与分页交互 |
| S4 life-798 `ui/ScoreUiState.kt` | complete | 积分状态解析：`accScoreRsp.validScore/totalScore`；积分流水收入/支出判断与标题；金额按 1000 积分 = ¥1.00；失败与空记录分开提示 | `specs/score-records` | A14 | covered | 积分明细的解析与状态语义 |
| S5 life-798 `ui/WaterBillUiState.kt` | complete | 接水账单解析与支付明细：钱包礼品金、其他金额支付、积分抵扣（`promo.type=4` / `discount`）分段；列表无 `promo` 时以详情为准；金额校验 | `specs/score-records` | A16 | covered | 消费记录金额构成 |
| S6 life-798 `WalletActivity.kt` | complete | 钱包页：钱包选择、充值产品选择、下单、`trans/prepay/21` 拉起支付宝、待确认订单可查询、支付宝结果码文案、积分兑换档位（100/1000 积分）与份数确认、兑换后刷新余额与积分并核对账单、账号或 Token 变化后中断旧请求 | `specs/wallet` | A19–A25 | covered | 充值与兑换的主流程 |
| S7 life-798 `WalletModels.kt` | complete | 钱包响应 `data.aw`/`data.eps` 解析；产品 `curPrice/ogiPrice/desc`；创建订单返回订单号；预支付返回支付串；充值订单状态 1/2/3/4/5/9；积分兑换请求体 `{ep:{id},score,type:1}`、可用积分取 `data.score`、兑换返回 `data.sn` 并核验 `data.bill.status=3`；兑换失败不得认定成功 | `specs/wallet` | A20–A25 | covered | 接口字段与成功判定 |
| S8 life-798 `IlifeApi.java` 资金相关端点 | complete | `GET /acc/wallet/owner`、`GET /acc/score/acc-score`、`POST /acc/score/score-use`、`GET /bill/view-full`、`GET /prd/lst?eid=&type=1&status=1&all=false&did=&page=0&size=100&hasCount=false`、`POST /bill/save`、`GET /trans/prepay/21?id=`、`GET /bill/lst-owner?page=&size=20`、`GET /acc/score/score-lst?page=0&size=200&hasCount=1`；资金类请求使用应用 Token（`1,1` 请求头） | `specs/wallet`、`specs/score-records` | A15、A16、A19–A25 | covered | 客户端契约 |
| S9 life-798 `WaterEstimate.kt` + `WaterUsageSettings.kt` | complete | 预估水量模型：可见开关、金额（默认 0.16 元）、水量（默认 500 ml）；水量 = 积分 / 1000 × 水量 ÷ 金额；<1000 ml 取整到 10 ml，≥1000 ml 用 L 保留一位小数；设置全局生效 | `specs/water-estimate`、`specs/water-usage` | A11、A26–A28 | covered | 估算换算与持久化 |
| S10 life-798 `ui/WaterUsageSettings.kt` | complete | 设置行与对话框：显示开关、金额/水量输入、正数校验、比例恢复默认、说明“适用于全部账号和设备、只影响首页/统计/通知、历史按当前比例重算、不改变实际消费” | `specs/water-estimate` | A26 | covered | 设置交互与提示 |
| S11 life-798 `WaterConsumptionParser.kt` 完成文案 | complete | 完成提示：有费用且开启估算时“本次消费 ¥x.xx · 水量约 …”；关闭估算只显示消费；零费用显示“本次未产生费用” | `specs/water-estimate` | A27 | covered | 预估水量在完成提示中的应用 |
| S12 life-798 `ui/UsageHistoryStore.kt` + `UsageHistoryLedgerTest.kt` | complete | 本地优先的日汇总：服务端窗口缩短后本地历史保留；同一流水/订单去重；旧积分记录迁移到账单后只补差额；撤销旧误计只做一次；今日/本月/本年按本地时区 | `specs/water-usage`、`specs/score-records` | A5、A17 | covered | 消费统计的可靠性与多账号隔离 |
| S13 life-798 `ui/DashboardUiState.kt` + `ui/DashboardScreen.kt` | complete | 消费统计卡展示今日/本月/本年花费与估算水量；设置入口位于“我的-应用设置”；钱包/积分合计与用水/积分登录状态 | `specs/water-usage`、`specs/water-estimate` | A1、A12、A26 | covered | 统计入口与设置入口 |
| S14 ilife798 `ui/page/score/ScorePage.kt` + `ui/page/bill/BillPage.kt` | complete | 多账号积分明细分页与筛选、账单状态筛选、账单详情页；仅作交互参考 | — | — | background | 不作为必需行为，避免扩大范围 |
| S15 ilife798 `pay/Alipay.*` | complete | Android 使用支付宝 SDK `PayTask`；iOS 无 SDK，使用 `alipays://` URL Scheme 跳转，结果需用户手动核对；结果码映射 | `specs/wallet` | A21、A23 | covered | 充值平台实现的可行性依据 |

说明：`docs/comet/specs/water-usage/spec.md` 是旧格式完整目标规格（Requirement 标题没有稳定小写 ID），本次按“旧 capability 继续编辑完整目标 Spec”的方式在 change 内提交完整目标规格，不使用 `delta.yaml`。

# 现状与差距

drink_798 已有：

- 首页钱包/积分余额条（只读）：`lib/features/home/home_page.dart`、`home_controller.dart`、`lib/core/services/drink_api_service.dart`。
- 当前账号用水历史：`lib/features/usage/usage_history_page.dart`、`usage_history_controller.dart`、`lib/core/models/water_usage.dart`；今日/本月/本年花费与固定比例估算水量。
- 接水结算后按账单明细上报本次消费（钱包 + 积分抵扣）。

drink_798 缺失：

- 积分明细（收支流水）页面；当前只有积分余额数字。
- 按账号并列的积分与接水消费记录（life-798 的“积分与消费记录”页）。
- 多账号消费统计（当前统计只覆盖当前账号，且首页卡只用第一页记录）。
- 钱包充值：钱包列表、充值产品、创建订单、支付宝支付、订单核对。
- 积分兑换：固定档位兑换到钱包并核验兑换账单。
- 预估水量设置：目前固定 `¥0.16 ↔ 500 ml`，写入模型常量，不可隐藏、不可改比例。
- 资金类接口的应用 Token 使用方式：现有余额接口用当前主 Token；充值/兑换/账单分页需要按账号取应用 Token（`appToken`），并处理缺失或过期。

此前 change 已将上述未做项明确列为非目标：`docs/comet/archive/2026-12-11-points-as-money/brief.md`、`docs/comet/archive/2026-12-12-water-usage-history/brief.md`。本次是范围扩展，不推翻旧结论。

# 关键决定

- Q1 已确认：本次补齐全部四项——各账号积分与消费记录、钱包充值、积分兑换、预估水量设置。
- Q2 已确认：新增独立“积分与消费记录”页，按账号分组；页内切换“积分明细 / 接水消费”，各自分页与展开。
- Q3 已确认：钱包充值同时支持 Android 与 iOS。Android 使用支付宝 SDK；iOS 使用 `alipays://` URL Scheme，客户端不认定支付成功，结果由用户返回后查询核对。
- Q4 已确认：预估水量设置入口放在用水历史页右上角。
- 入口：首页设置弹层新增“积分与消费记录”“钱包与充值”两行；记录页顶部提供钱包入口。
- 资金与账单类接口使用账号的应用 Token；短信登录或导入账号缺少应用 Token 时，相关页面提示“需要用水登录”，不自动复用主 Token。
- 积分概览使用主 Token 的 `/acc/score/mission-lst` 与 `/acc/score/score-lst`；接水记录、钱包、充值、兑换与账单详情使用应用 Token。
- 兑换档位固定 100/1000 积分；只有兑换账单 `status=3` 才算完成。
- 预估计算只用于展示，不参与结算；历史水量随当前比例重算。

# 范围

## 用户可见行为

- 首页设置弹层新增“积分与消费记录”和“钱包与充值”入口；已登录用户可进入对应页面。
- “积分与消费记录”页按账号并列展示：顶部积分概览；每账号可用/累计积分、现金等值、积分收支；“接水消费”视图按账号展示已完成饮水账单、支付构成、加载更多与按已加载记录计算的今日/本月/本年统计。
- “钱包与充值”页：选择钱包与充值产品，确认后创建订单并拉起支付宝；保留待确认订单并提供查询；钱包页内提供积分兑换（100/1000 档位、份数确认、兑换后核对账单）。
- 用水历史页右上角新增预估水量设置：显示开关、金额/水量比例、恢复默认；设置全局生效并作用于首页、历史、记录页统计与接水完成提示。
- 所有资金操作只提交一次；结果不明确时提示核对，不自动重试。

## 目录结构

### 新建

- `lib/core/models/score_records.dart`：积分概览、积分流水解析与收入/支出判断、格式化。
- `lib/core/models/wallet.dart`：钱包、充值产品、订单状态、充值请求体、积分兑换请求/结果解析。
- `lib/core/models/water_estimate.dart`：预估水量模型、比例换算、格式化与校验。
- `lib/core/services/alipay_service.dart`：支付宝平台通道（Android SDK、iOS URL Scheme）与统一结果类型。
- `lib/features/records/score_records_controller.dart`：按账号加载积分与账单、分页、支付明细、账号隔离。
- `lib/features/records/score_records_page.dart`：积分概览、账号卡片、双视图、加载更多与状态。
- `lib/features/wallet/wallet_controller.dart`：钱包/产品/订单/兑换状态机与请求编排。
- `lib/features/wallet/wallet_page.dart`：钱包选择、产品选择、充值确认、订单查询、积分兑换界面。
- `lib/features/settings/water_estimate_settings_sheet.dart`：预估水量设置对话框。
- `test/core/models/score_records_test.dart`、`test/core/models/wallet_test.dart`、`test/core/models/water_estimate_test.dart`。
- `test/core/services/alipay_service_test.dart`。
- `test/features/records/score_records_controller_test.dart`、`score_records_page_test.dart`。
- `test/features/wallet/wallet_controller_test.dart`、`wallet_page_test.dart`。
- `test/features/settings/water_estimate_settings_test.dart`。
- 变更内目标规格：`specs/score-records/spec.md`、`specs/wallet/spec.md`、`specs/water-estimate/spec.md`、`specs/water-usage/spec.md`。

### 修改

- `lib/core/services/drink_api_service.dart`：新增积分流水、钱包、充值产品、创建订单、预支付、订单查询、积分兑换接口；支持按账号使用应用 Token；保留现有余额与用水接口行为。
- `lib/core/models/water_usage.dart`：水量换算改为使用可配置比例，默认值保持 `¥0.16 ↔ 500 ml`；保留现有摘要与格式化入口。
- `lib/features/usage/usage_history_controller.dart`、`usage_history_page.dart`：接入可配置估算与右上角设置入口。
- `lib/features/home/home_controller.dart`、`home_page.dart`：设置弹层新增两个入口；完成提示附加估算水量；设置变化后刷新统计。
- `lib/core/services/account_service.dart`：按账号读取应用 Token，必要时提示重新登录；不改变现有导入与探测语义。
- `android/app/build.gradle.kts`：加入支付宝 SDK 依赖。
- `android/app/src/main/kotlin/.../MainActivity.kt`（实际路径以项目为准）：新增支付宝支付 MethodChannel。
- `ios/Runner/Info.plist`：声明 `alipays`/`alipay` URL Scheme 查询。
- 相关测试替身与既有页面测试。

### 明确不建

- 不新增后端、数据库或服务端接口。
- 不做积分任务、签到、抽奖、积分转赠。
- 不做图表、导出、历史补录或手动改账。
- 不修改真实计费、结算级联或积分抵扣规则。
- 不在 iOS 上引入支付宝 SDK。

# 非目标

- 不把 life-798 的积分任务、签到、桌面小部件、主题、自动更新纳入本次。
- 不保证支付宝在无支付宝客户端或未安装环境下的支付成功；结果待确认时只提示核对。
- 不新增服务端兑换档位或比例配置。
- 不改动现有账号存储、Token 导入解析、设备选择与结算上报的既有行为，除非为接入新能力所必需。
- 不在本次实现积分明细筛选、账单类型筛选等 ilife798 的扩展交互。

# 约束

- 金额一律按分/毫取整比较，避免浮点误差；积分固定 1000 积分 = ¥1.00。
- 充值与兑换属于资金操作：网络结果不明确时不得自动重试或重复提交；只能让用户查询/核对。
- 所有异步响应必须用账号/令牌 epoch 校验，账号切换后旧响应不得写回。
- 不记录完整 Token；日志与诊断沿用现有脱敏规则。
- Token 使用：积分概览与积分流水使用主 Token；钱包、充值、兑换、账单分页与账单详情使用应用 Token。
- 支付宝 iOS 使用 `alipays://platformapi/startapp?appId=20000125&orderSuffix=<percent-encoded orderInfo>`；Android 使用 `com.alipay.sdk:alipaysdk-android`。
- 旧格式 `water-usage` 规格以完整目标 Spec 提交，不使用 `delta.yaml`。
- 只做目标编辑，不整体格式化既有文件（项目已有 Dart 3.8 格式重排经验）。

# 验收示例

- A1 首页入口：已登录且成功取得第一页账单与积分流水时，首页显示“今日用水”卡（今日花费与当前估算水量），点击进入用水历史页；查询失败或未加载时以 `--` 占位，不弹错误。
- A2 未登录：首页隐藏用水卡；历史页显示登录提示，且不发送账单或积分流水请求。
- A3 记录列表：只展示 `type=91`、`status=3`、`cata=6`（缺失兼容）的已完成饮水账单，最新在前、按 `id` 去重；每条显示设备名、时间、总花费与估算水量（估算开启时）。
- A4 费用合并：总花费 = 钱包实付 + 积分抵扣（1000 积分 = ¥1）；有积分抵扣时显示构成；无积分记录按钱包实付；积分流水失败时仍展示记录并注明仅含钱包支付；钱包实付为零的积分全额抵扣账单总额正确。
- A5 汇总：今日/本月/本年按已加载记录与本地时区计算，翻页或刷新后更新；无记录显示 `¥0.00` 与 `0 ml`；未加载或失败以 `--` 占位；页面标注统计范围。
- A6 分页：每页 20 条；加载更多按 `id` 去重追加；末页隐藏；加载更多失败保留已有记录并可重试。
- A7 状态：空态、首次加载失败的重试、刷新失败保留数据；失败不得渲染成“暂无记录”。
- A8 刷新：下拉刷新重新加载第一页并替换记录与汇总；刷新失败保留已有数据。
- A9 账号隔离：切换账号后旧账号在途响应不得写回；历史页只展示当前账号数据。
- A10 时间：秒与毫秒时间戳均可解析；今日/本月/本年按本地日期划分；无有效时间的账单不进入列表。
- A11 估算换算：按当前设置比例换算（默认 ¥0.16 ↔ 500 ml），不足 1000 ml 四舍五入到 10 ml，达到 1000 ml 用 L 保留一位小数；估算关闭时不显示水量；页面注明为估算值。
- A12 布局：首页卡、汇总卡、记录项与设置入口在深色、紧凑布局和大字号下不溢出。
- A13 记录页入口与分组：登录后可从首页设置弹层或账号相关入口打开“积分与消费记录”页；按本地账号并列展示；顶部显示已获取账号数与可用积分合计；无账号时显示空态且不请求。
- A14 积分概览与明细：每账号显示可用/累计积分与现金等值（1000 积分 = ¥1）；积分流水按收入/支出显示符号、标题与时间；收入/支出判断符合已核验规则；空记录、加载中与查询失败分开呈现，失败不显示为零。
- A15 接水消费记录：无应用 Token 的账号提示“完成设备登录后可查看接水记录”且不请求、不伪造空态；有应用 Token 的账号只展示已完成饮水账单，时间倒序、按 `id` 去重，显示设备名、时间与总花费。
- A16 支付构成：展开时请求账单详情并校验 `id/type/cata/status`；展示总花费、礼品金、其他金额与积分抵扣（仅 `promo.type=4` 的 `discount`）；列表 `payment=0` 但详情有积分抵扣时总额正确；金额异常显示错误并可重试。
- A17 记录分页与账号统计：每页 20 条，加载更多去重追加、末页隐藏；每账号按已加载记录显示今日/本月/本年花费与估算水量，并标注“仅统计已加载记录”；未加载时以 `--` 占位。
- A18 记录页隔离与可读性：切换账号丢弃旧响应；加载中、空、失败、Token 失效、缺少应用 Token 状态明确；深色/紧凑/大字号不溢出。
- A19 钱包入口与前置：从记录页或首页设置弹层进入“钱包与充值”；无应用 Token 时提示需要用水登录并提供前往账号管理，且不发送资金请求；有应用 Token 时加载钱包与可用积分。
- A20 钱包与产品：解析 `data.aw` 与 `data.eps[]`，显示钱包名称与余额并可选择；产品显示名称、现价、原价（若有）与描述并去重；空产品显示明确空态，网络失败显示失败与重试。
- A21 充值下单与支付：确认后创建一次订单并拉起支付宝；Android 结果码 9000/8000/6004/6001/其他分别给出成功/处理中/取消/失败文案；iOS 使用 `alipays://` 跳转，未安装时提示，跳转后提示结果待确认；进行中禁止重复下单。
- A22 充值核对：支付成功或处理中后可查询订单；`status=3` 提示已付款并刷新钱包、积分与记录；4/9 提示失败/取消；其他或查询失败提示待确认并保留查询入口，提醒不要重复充值。
- A23 iOS 充值：通过支付宝 URL Scheme 跳转，不在客户端认定支付成功；用户返回应用后可手动查询结果。
- A24 积分兑换：显示可用积分（`data.score`）；档位固定 100/1000；份数为 1..可用/档位；合计为档位×份数；非法或不足不可提交；只提交一次，进行中禁止重复。
- A25 兑换核对：返回 `data.sn` 后核对 `data.bill.id` 与 `status`；只有 `status=3` 提示兑换完成与目标钱包；缺失/不匹配/非 3 时提示待确认并提醒勿重复；完成或核对后刷新钱包与积分。
- A26 估算设置：用水历史页右上角打开设置；包含显示开关、金额与水量输入、恢复默认、说明；非法输入不可保存；关闭估算后各界面不显示水量但金额不变；深色/紧凑/键盘下可用。
- A27 估算应用：首页、历史汇总与记录、记录页账号统计、接水完成提示均按当前比例显示水量；修改比例后历史同步重算；实际消费金额不变；零费用不显示水量。
- A28 设置默认与持久化：默认 `visible=true`、`0.16`、`500`；修改后重启仍生效；设置损坏时回退默认；恢复默认回到 0.16/500。

# Open questions

无。
