# wallet Specification

## Purpose

定义应用的账户资金操作页：使用账号的应用 Token 读取钱包与充值产品，创建充值订单并拉起支付宝，查询充值结果；同时提供固定档位的积分兑换，并在兑换后核对账单状态。资金操作只提交一次，结果不明确时以查询和用户核对为准，不自动重试或猜测成功。

## Requirements

### Requirement: Wallet page requires an app token

用户 SHALL 能从积分与消费记录页或首页进入“钱包与充值”页。页面 SHALL 使用当前账号的应用 Token 请求资金接口；账号没有应用 Token 时 SHALL 显示“需要用水登录”，说明钱包与充值使用设备登录信息，并提供前往账号管理页的入口，且 SHALL NOT 发送钱包、产品、订单或兑换请求。

#### Scenario: Missing app token

验收：A19

- **WHEN** 当前账号没有应用 Token 时打开钱包页
- **THEN** 页面显示需要用水登录的提示与“前往账号管理”
- **AND** 不发送钱包、充值产品或兑换请求

#### Scenario: App token present

验收：A19

- **WHEN** 当前账号拥有应用 Token
- **THEN** 页面加载钱包与可用积分
- **AND** 显示当前账号名称

### Requirement: Wallet list and recharge products

钱包 SHALL 从 `/acc/wallet/owner`（应用 Token）读取 `data.aw` 与 `data.eps[]`，每个钱包 SHALL 包含端点 ID、端点名称、所有者 ID 与余额。余额 SHALL 依次取 `total`、`olCash`、`balance`，都缺失时按 0 处理；同一端点与所有者的重复条目 SHALL 去重。用户 SHALL 能选择一个钱包作为充值与兑换目标。

充值产品 SHALL 从 `/prd/lst?eid=<endpointId>&type=1&status=1&all=false&did=&page=0&size=100&hasCount=false`（应用 Token）读取，展示名称、现价 `curPrice`、原价 `ogiPrice`（可选）与描述 `desc`；重复产品按展示名称、价格、原价与描述去重。没有产品时 SHALL 显示明确空态，不显示为加载失败。

#### Scenario: Multiple wallets

验收：A20

- **WHEN** 钱包响应包含主钱包与多个端点钱包
- **THEN** 页面列出每个钱包的名称与余额
- **AND** 用户可选中其中一个作为目标钱包

#### Scenario: Discounted product

验收：A20

- **WHEN** 产品现价低于原价
- **THEN** 显示现价并同时显示带删除线的原价
- **AND** 产品描述与名称重复时不重复展示

#### Scenario: No product

验收：A20

- **WHEN** 选中钱包的产品列表为空
- **THEN** 页面显示“该钱包暂无充值产品”
- **AND** 充值按钮不可用

### Requirement: Recharge creates one order and launches Alipay

用户确认充值时，应用 SHALL 向 `/bill/save`（应用 Token）提交一次订单：`{"cata":1,"contact":{"id":ownerId},"ep":{"id":endpointId},"note":"钱包充值","owner":{"id":ownerId},"prds":[{"id":productId,"count":1}]}`。创建成功后 SHALL 读取响应 `data` 作为订单号，并请求 `/trans/prepay/21?id=<orderId>`（应用 Token）取得支付串。

Android SHALL 调用支付宝 SDK 的 `PayTask.payV2`；`resultStatus=9000` 视为成功，`8000`/`6004` 视为处理中，`6001` 视为已取消，其他视为失败并展示 `memo`。iOS SHALL 使用 `alipays://platformapi/startapp?appId=20000125&orderSuffix=<percent-encoded orderInfo>` 跳转支付宝；未安装支付宝时 SHALL 提示，跳转成功时 SHALL 返回“支付结果确认中，请稍后刷新余额”，不得自动认定支付成功。

充值进行中 SHALL 禁止重复创建订单；账号或应用 Token 变化后，旧请求结果 SHALL 被丢弃。

#### Scenario: Successful Android payment

验收：A21

- **WHEN** 用户确认充值且 Android 支付宝返回 `resultStatus=9000`
- **THEN** 应用查询本次订单状态
- **AND** 不再次创建同一订单

#### Scenario: Cancelled payment

验收：A21

- **WHEN** 支付宝返回 `resultStatus=6001`
- **THEN** 页面提示“已取消支付”
- **AND** 不把订单当作成功，也不自动重试

#### Scenario: Payment result unavailable

验收：A21

- **WHEN** 支付宝返回 `8000`、`6004` 或 iOS 跳转成功
- **THEN** 页面提示支付结果确认中，并保留本次待确认订单
- **AND** 提供“查询本次充值结果”入口

#### Scenario: Repeated tap during recharge

验收：A21

- **WHEN** 充值请求或支付进行中用户再次点击充值
- **THEN** 应用不创建第二个订单
- **AND** 当前状态仍可被用户理解

### Requirement: Recharge result is verified by bill status

支付成功或结果处理中后，用户 SHALL 能通过 `/bill/view-full?id=<orderId>`（应用 Token）查询本次充值订单。返回账单 `id` 必须与订单号一致；`status=3` SHALL 视为已付款，清除待确认状态并刷新钱包、积分与记录；`status=4` SHALL 提示付款失败；`status=9` SHALL 提示订单已取消；其他状态 SHALL 提示尚未确认付款，并明确“如已付款，请勿重复充值”。订单查询失败 SHALL 保留待确认状态并可再次查询。

#### Scenario: Paid order

验收：A22

- **WHEN** 查询返回订单 `status=3`
- **THEN** 页面提示充值订单已付款
- **AND** 刷新钱包余额、可用积分与消费记录

#### Scenario: Failed or cancelled order

验收：A22

- **WHEN** 查询返回订单 `status=4` 或 `status=9`
- **THEN** 分别提示付款失败或已取消
- **AND** 不再保留待确认订单

#### Scenario: Pending order

验收：A22

- **WHEN** 查询返回未确认状态或查询失败
- **THEN** 页面提示尚未确认付款
- **AND** 明确提示已付款时不要重复充值，并保留查询入口

### Requirement: Score exchange tiers and submission

钱包页 SHALL 显示当前账号可用积分，来源为 `/acc/score/acc-score`（应用 Token）的 `data.score`；缺失或格式错误 SHALL 显示失败提示，不得用零伪装成功。兑换档位固定为 100 与 1000 积分，每档等价 `¥0.10` 与 `¥1.00`。用户选择档位后 SHALL 输入整数份数；份数必须大于 0 且不超过 `可用积分 / 档位`。合计积分 SHALL 为档位 × 份数，且 SHALL 只提交一次 `POST /acc/score/score-use`，请求体为 `{"ep":{"id":endpointId},"score":<合计>,"type":1}`。提交过程中 SHALL 禁止重复提交，账号或 Token 变化后旧响应 SHALL 被丢弃。

#### Scenario: Valid quantity

验收：A24

- **WHEN** 可用积分为 5000，用户选择 1000 档位的 3 份
- **THEN** 确认框显示合计消耗 3000 积分、兑换 `¥3.00`
- **AND** 只提交一次 `score=3000`

#### Scenario: Quantity exceeds available score

验收：A24

- **WHEN** 可用积分为 500，用户选择 1000 档位
- **THEN** 无法提交兑换
- **AND** 页面提示份数无效或积分不足

#### Scenario: Missing available score

验收：A24

- **WHEN** 可用积分接口失败或缺少 `data.score`
- **THEN** 页面显示可用积分加载失败
- **AND** 不把可用积分当作 0 继续提交

### Requirement: Exchange result is verified by bill

兑换提交成功后，应用 SHALL 读取响应 `data.sn` 作为账单号，并请求 `/bill/view-full?id=<sn>`（应用 Token）核对 `data.bill.id` 与 `status`。只有 `status=3` 时 SHALL 提示“兑换已完成，¥x.xx 已兑换至「钱包名」”。缺少账单号、账单不匹配或状态不是 3 时 SHALL 提示“兑换结果待确认，请先核对官方记录，勿重复兑换”。无论核对结果如何，SHALL 刷新钱包余额与可用积分；不得因结果不明确自动重试兑换。

#### Scenario: Exchange completed

验收：A25

- **WHEN** 兑换返回账单号且账单状态为 3
- **THEN** 页面提示兑换完成与目标钱包
- **AND** 刷新钱包余额与可用积分

#### Scenario: Exchange result unclear

验收：A25

- **WHEN** 兑换成功响应缺少账单号，或账单不匹配，或账单状态不是 3
- **THEN** 页面提示结果待确认，并提醒勿重复兑换
- **AND** 不自动重新提交兑换

#### Scenario: Exchange request fails

验收：A25

- **WHEN** 兑换请求返回业务失败
- **THEN** 页面显示失败原因并保留可用积分
- **AND** 不重复提交，仅允许用户核对后手动再次操作

### Requirement: Wallet states and layout stay readable

钱包页 SHALL 区分加载中、无钱包、无产品、待确认订单、成功与失败。所有操作 SHALL 在支付宝 SDK 不可用、网络失败或账号切换时给出可理解的结果。页面 SHALL 在浅色、深色、紧凑布局和大字号下不溢出，关键交互 SHALL 提供稳定 Key 供测试定位。

#### Scenario: Network failure loading wallets

验收：A19

- **WHEN** 钱包请求失败
- **THEN** 页面显示失败原因与重试入口
- **AND** 不显示为“暂无可充值钱包”

#### Scenario: Compact and large text

验收：A21

- **WHEN** 页面以 320×568 和 1.3 倍文字缩放渲染
- **THEN** 钱包卡、产品卡与确认框不出现布局溢出
- **AND** 金额与按钮文字仍可辨认
