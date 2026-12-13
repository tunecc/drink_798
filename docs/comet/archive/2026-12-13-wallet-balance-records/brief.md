# 目标

修复首页钱包余额在钱包页充值/积分兑换后不更新的问题，并让首页及用水相关功能按“账号实际拥有的 Token”选择正确通道；点击首页积分区域可直接进入“积分与消费记录”；该页每个账号卡片默认展开，并可通过账号卡片右侧的三角按钮折叠/展开。

# 现状调查

- 首页余额由 `HomeController._loadBalances()` 调用 `DrinkApiService.accountBalance()`；后者通过 `_authOptions()` 使用当前活动 Token（通常是主 Token，且不发送 `ApplicationType`）请求 `/acc/wallet/owner` 与 `/acc/score/acc-score`。
- 钱包页 `WalletController` 使用当前账号的 `appToken` 调用 `walletOwnerForToken()`（`ApplicationType 1,1`、`VersionCode 3.1.9`），并按 `aw` / `eps` 解析钱包列表，默认选中 `parseWallets(...).first`。
- 首页 `_loadUsageSummary()` 与用水历史页 `UsageHistoryController` 仍调用 `billListPage()` / `scoreLogList()`，两者都走 `_authOptions()` 的活动 Token 通道。
- 从钱包页返回首页时，只调用 `refreshUsageSummary()`，没有刷新余额。
- 首页积分区域目前不可点击；“积分与消费记录”入口在首页设置菜单。
- “积分与消费记录”页的账号卡片始终展开，没有账号级折叠；每笔账单有独立的展开箭头。
- 记录页已按账号选择 Token：积分概览/积分流水用主 Token（缺失时回退 `appToken`），账单只用 `appToken`。
- 这些差异会造成：兑换后首页余额保持旧值或占位；首页与钱包页读取不同 Token 通道；只有设备 Token 的用户在首页/用水历史拿不到数据；账号卡片无法按账号收纳。

# 范围

## 修改

- `lib/core/services/drink_api_service.dart`：
  - 新增按账号显式 Token 获取余额的方法：钱包使用 `appToken`（`1,1`），积分使用主 Token（`1,5`），主 Token 缺失时积分回退 `appToken`（`1,1`）。
  - 钱包余额解析与钱包页一致：使用 `parseWallets` 的顺序（`aw` 优先，其次 `eps` 第一个），取第一项余额；不再按 eid 匹配，也不再因多钱包无匹配而返回 null。
  - 账单分页与积分流水查询支持显式 Token：账单用 `appToken`（`1,1`），积分流水主 Token 优先（`1,5`）、缺失时回退 `appToken`（`1,1`）。
- `lib/features/home/home_controller.dart`：
  - 余额读取按下方 Token 选择矩阵使用当前账号 Token；新增公开的余额刷新方法。
  - 今日用水的账单与积分流水改用显式 Token；无 `appToken` 时不发账单请求，汇总保持占位。
  - 保持未登录隐藏、失败保留旧值、账号切换丢弃旧响应的现有行为。
- `lib/features/home/home_page.dart`：
  - 积分区域整体可点击，进入 `ScoreRecordsPage`。
  - 从钱包页返回时刷新余额与今日用水；从积分与消费记录页返回时同样刷新。
- `lib/features/records/score_records_page.dart`：
  - 账号卡片默认展开；每张卡片右侧增加折叠/展开按钮，折叠时隐藏该账号内容，再次点击恢复。
- `lib/features/usage/usage_history_controller.dart` + `usage_history_page.dart`：
  - 账单与积分流水改用当前账号的显式 Token。
  - 无 `appToken` 时不发账单请求，显示“完成设备登录后可查看用水记录”的不可用状态，而不是可重试的“获取失败”。
- 测试：`test/core/services/drink_api_service_bill_balance_test.dart`、`test/features/home/home_page_ui_test.dart`、`test/features/home/home_shell_test.dart`、`test/features/records/score_records_page_test.dart`、`test/features/usage/*` 及对应 fake。

## 不修改

- 钱包页的充值、兑换、支付、多钱包选择与余额刷新逻辑。
- 记录页每笔账单的展开/收起与分页逻辑。
- 记录页积分/账单接口的 Token 选择规则（已符合下方矩阵）。
- 账号导入、登录、重新检测的既有逻辑。

# 关键决定

- D1：首页钱包余额取钱包页默认钱包，即 `parseWallets` 顺序中的第一项（`aw` 优先，否则第一个 `eps`）；首页不新增钱包选择器。
- D2：首页积分区域整体可点击，进入“积分与消费记录”；保留现有“今日用水”卡入口。
- D3：记录页每个账号卡片默认展开；折叠只影响展示，不改变数据加载与分页，再次点击恢复且不丢失已加载内容与每笔账单的展开状态。
- D4：余额请求失败时保留旧值；未登录时隐藏余额区且不发请求（沿用现有行为）。
- D5：Token 选择必须适配账号实际拥有的 Token，不把任一通道的 Token 用于另一通道，也不使用旧的活动 Token 通道。矩阵如下：

| 功能 | 优先 Token | 缺失时 | 请求头 |
| --- | --- | --- | --- |
| 钱包余额 / 钱包页 | `appToken` | 不请求，首页显示 `--`，钱包页提示“需要用水登录” | `ApplicationType 1,1` + `VersionCode 3.1.9` |
| 积分余额 | 主 Token | 回退 `appToken` | 主 `1,5`；回退 `1,1` |
| 今日用水 / 用水历史账单 | `appToken` | 不请求，首页占位；历史页显示需设备登录 | `ApplicationType 1,1` + `VersionCode 3.1.9` |
| 今日用水 / 用水历史积分流水 | 主 Token | 回退 `appToken` | 主 `1,5`；回退 `1,1` |
| 记录页积分概览 / 积分明细 | 主 Token | 回退 `appToken` | 主 `1,5`；回退 `1,1` |
| 记录页账单 | `appToken` | 不请求，提示“完成设备登录后可查看接水记录” | `ApplicationType 1,1` + `VersionCode 3.1.9` |

  由此得到的账号形态行为：
  - 双 Token：钱包/账单用 `appToken`，积分/积分流水用主 Token。
  - 仅设备 Token（`appToken` 非空、主 Token 为空）：钱包、积分、账单、用水历史全部可用；积分与积分流水回退 `appToken` + `1,1`。
  - 仅主 Token（主 Token 非空、`appToken` 为空）：积分与积分流水可用；钱包显示 `--` 且不发请求；首页今日用水占位且不发账单请求；用水历史页显示需设备登录；记录页账单页签提示设备登录。
- D6：刷新时机：从钱包页、积分与消费记录页返回首页时刷新余额与今日用水；现有启动、账号切换、应用恢复时的刷新保持不变。

# 非目标

- 不改变充值、兑换、支付金额或结算规则。
- 不改变记录页账单详情的数据来源与金额解析。
- 不修复与本次无关的账单详情 `cata` 缺省问题、钱包待支付订单持久化问题（建议另开 change）。
- 不改变“积分与消费记录”页默认页签（仍为“积分明细”）。
- 不把 token、手机号或测试凭据写入仓库、日志或外部服务。
- 不引入新依赖。

# 验收示例

- A1：双 Token 账号在钱包页把 100 积分兑换为 0.10 元后返回首页，首页钱包余额显示与钱包页默认钱包一致的 0.10 元，无需重启或重新登录。
- A2：首页余额请求中，钱包 `/acc/wallet/owner` 使用 `appToken`、`ApplicationType: 1,1`、`VersionCode: 3.1.9`；积分 `/acc/score/acc-score` 使用主 Token、`ApplicationType: 1,5`；不再使用活动 Token 且不带 `ApplicationType` 的旧通道。
- A3：钱包响应包含多个 `aw`/`eps` 条目时，首页显示 `parseWallets` 第一项（`aw` 优先）的余额，与钱包页默认选中项一致；不再因缺少 eid 匹配显示 `--`。
- A4：仅设备 Token 的账号，首页钱包、积分、今日用水均正常显示；积分与积分流水使用 `appToken` + `1,1`；记录页积分、账单与用水历史页均正常。
- A5：仅主 Token 的账号，首页钱包显示 `--` 且不发送钱包请求；今日用水显示占位且不发送账单请求；积分正常显示并可用主 Token 查看积分明细；用水历史页显示“完成设备登录后可查看用水记录”；记录页账单页签显示“完成设备登录后可查看接水记录”，积分部分正常。
- A6：点击首页积分区域（数值与现金等价文本所在区域）进入“积分与消费记录”页；从该页返回后首页余额与今日用水刷新。
- A7：记录页每个账号卡片右侧有折叠按钮且默认展开；点击后该账号的积分概览、页签与列表隐藏，按钮切换为展开态；再次点击恢复，期间不重新发起请求，已加载分页与每笔账单展开状态保持。
- A8：多账号时折叠一个账号不影响其他账号的展开状态与数据。
- A9：从首页设置菜单进入钱包页或积分与消费记录页再返回，首页余额同步最新值；原有“今日用水”卡进入用水历史的入口保持可用。
- A10：未登录时首页余额区与今日用水隐藏且不发请求。
- A11：余额请求失败时保留上一次成功值；首次失败以 `--` 占位，不弹错误（保持现状）。
- A12：既有记录页积分/账单分页、账单行展开、钱包充值/兑换、多钱包选择不回归。
- A13：`fvm flutter analyze` 无 issue；`fvm flutter test --no-pub` 全部通过。
