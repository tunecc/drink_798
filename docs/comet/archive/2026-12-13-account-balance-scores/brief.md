# 目标

账号管理页的每张账号卡片直接显示该账号的钱包余额与积分，并重新排布卡片空间，让新增数值与现有的名称、状态、双 Token、操作按钮在常规屏幕和小屏大字号下都清晰、不拥挤。

# 范围

- `lib/features/account/account_page.dart`：在账号卡片的 Token 信息与操作按钮之间加入“账号概览”指标条，显示钱包余额与积分；保留现有卡片选中态、头像、状态徽章、Token 行和四个操作按钮的稳定 key。
- `lib/features/account/account_controller.dart`：注入 `DrinkApiService`，为每个账号维护独立的余额加载状态；进入账号页时并行加载全部账号，重命名/导入/检测状态后刷新对应用户可见数值。
- 数值格式：
  - 钱包余额：`¥0.00`，取该账号 appToken 下的第一只钱包（与首页、钱包页默认钱包一致）。
  - 积分：整数千分位 + 折合金额（与首页积分展示一致）。用户已确认账号卡片只显示“钱包余额 + 积分”两列，不增加第三项独立数值。
  - 加载中显示占位进度，接口失败或该侧无数据显示 `--`，不阻塞其他账号。
- 刷新时机：账号页打开、账号检测状态完成、导入账号完成、重命名完成。不做定时轮询，也不新增下拉刷新。
- 测试：更新 `test/features/account/account_page_cards_test.dart`，覆盖数值展示、加载/缺失状态、深色模式、320×568 + 1.3 倍字号不溢出；现有账号页测试保持通过。

## 目录结构

### 修改

- `lib/features/account/account_page.dart`
  - 新增 `accountBalanceStripKey(id)`、`accountWalletBalanceKey(id)`、`accountScoreBalanceKey(id)`、`accountBalanceLoadingKey(id)` 等稳定 key。
  - `_AccountTile` 增加余额状态入参与指标条布局；卡片纵向间距收紧，避免新增一行后显得松散。
- `lib/features/account/account_controller.dart`
  - 新增可按账号读取的余额状态（加载中/成功/不可用），以及 `refreshBalances()` / 单账号刷新入口。
  - 使用 `DrinkApiService.accountBalance(mainToken:, appToken:)`，每账号一次调用并行取得钱包与积分。
  - 每个账号独立失败，不因一个账号 Token 过期导致整页无数据。
- `lib/core/services/account_service.dart`
  - 仅新增 `apiService` 只读 getter，让账号控制器复用账号服务同一个 `DrinkApiService` 实例；不改变现有行为。
- `test/features/account/account_page_cards_test.dart`
  - `_FakeAccountApi` 支持按 Token 返回不同余额；新增展示、加载、失败、紧凑深色布局用例。
- `test/features/account/account_page_test.dart`、`test/features/account/multi_account_flow_test.dart`
  - 仅在构造签名变化导致编译失败时补注入，不改变既有断言语义。

# 非目标

- 不改变首页、积分与消费记录页、钱包充值页的 UI 和行为。
- 不修改后端接口、余额/积分解析规则或 Token 通道选择逻辑。
- 不新增第三方依赖，不写入或输出 Token、手机号、测试凭据。
- 不做后台轮询、推送或跨页面实时同步；数值在账号页打开和上述刷新时机更新。
- 不合并、推送或发布，除非用户另行确认。

# 关键决定

- **数据来源**：复用 `DrinkApiService.accountBalance(mainToken:, appToken:)`。钱包只用 appToken（`/acc/wallet/owner` 第一只钱包），积分主 Token 优先、缺失回退 appToken，与首页现有语义一致。
- **一账号一状态**：`AccountController` 以账号 id 维护余额快照；加载失败只影响该卡片，指标显示 `--` 并允许下次刷新重试。
- **并发加载**：账号页打开时并行请求，限制同时在途数量，避免账号多时一次性打满连接；重复刷新复用仍在途的请求。
- **空间排布**：指标条放在 Token 行下方、操作按钮上方，两列等宽；小屏与 1.3 倍字号下允许折行，不压缩到溢出。卡片内边距和操作行间距同步收紧，保持整体节奏。
- **状态反馈**：加载中显示小型进度占位；无数据/失败显示 `--`；不弹全局错误提示，避免多账号连续失败刷屏。
- **后续刷新**：账号重检、导入、重命名后按账号刷新；不新增下拉刷新或定时轮询。

# 验收示例

- A1：账号管理页每张账号卡片显示该账号的钱包余额和积分；不同账号的数值互不串用。
- A2：钱包余额格式为 `¥0.00`，积分按千分位显示并带折合金额；缺失侧显示 `--`。
- A3：进入账号页自动加载全部账号余额；点按检测状态、导入账号或重命名后数值更新。
- A4：单个账号请求失败或 Token 过期时，仅该卡片显示 `--`，其他账号仍正常显示。
- A5：320×568 逻辑分辨率、1.3 倍字号下，卡片指标条、Token 行和操作按钮均不溢出，文字可读。
- A6：深色模式下指标条背景、标签和数值使用水主题深色配色，对比清晰。
- A7：现有账号卡片 key 与交互（选中、复制、重命名、检测、删除）保持不变，账号页相关测试全部通过。
- A8：`fvm flutter analyze --no-pub` 无新增问题，`fvm flutter test --no-pub` 全量通过。

# 已确认的用户决定

- 指标为两列：钱包余额 + 积分；积分旁附折合金额。“余额”按钱包余额理解，不新增第三项独立数值。
