# score-records Specification

## Purpose

定义应用如何按账号展示积分明细与接水消费记录：在同一页面并列本地保存的各个账号，显示可用/累计积分及其现金等值、积分收支流水，以及该账号已完成的饮水账单与支付构成。数据来自现有积分与账单接口，只做展示与分页，不修改积分、计费或结算规则。

## Requirements

### Requirement: Records page groups local accounts

登录后的用户 SHALL 能从首页或账号相关入口打开“积分与消费记录”页。页面 SHALL 按本地保存的账号并列展示，每个账号一张卡片，卡片 SHALL 显示账号显示名、可用积分、累计积分及现金等值。页面顶部 SHALL 显示已成功取得数据的账号数与这些账号的可用积分合计。没有本地账号时 SHALL 显示“暂无可查询账号”的空态，不发送查询请求。

#### Scenario: Open the records page with multiple accounts

验收：A13

- **WHEN** 用户已登录并打开“积分与消费记录”页
- **THEN** 页面按本地账号逐个展示卡片
- **AND** 顶部显示 `已获取账号数/账号总数` 与可用积分合计

#### Scenario: No local account

验收：A13

- **WHEN** 本地没有任何账号
- **THEN** 页面显示“暂无可查询账号”的空态
- **AND** 不发送积分或账单请求

### Requirement: Score overview and log parsing

每个账号 SHALL 从 `/acc/score/mission-lst`（主 Token）读取 `data.accScoreRsp` 的 `validScore` 与 `totalScore`；缺少 `totalScore` 时 SHALL 回退为 `validScore`。积分明细 SHALL 从 `/acc/score/score-lst?page=0&size=200&hasCount=1`（主 Token）读取，按发生时间展示最近记录。收入与支出 SHALL 按 `type=107` 或 `data.spend` 判为支出；`type=101`/`src=101` 判为收入；其余按方向文本与数值符号判断。积分 SHALL 以 `1000 积分 = ¥1.00` 显示现金等值。查询失败、无记录与加载中 SHALL 分别呈现，失败不得渲染为“暂无记录”。

#### Scenario: Score summary and cash equivalent

验收：A14

- **WHEN** 某账号返回 `validScore=2380`、`totalScore=66595`
- **THEN** 卡片显示可用积分 `2380` 与累计积分 `66595`
- **AND** 分别显示 `≈¥2.38` 与 `≈¥66.60` 的现金等值

#### Scenario: Income and expense direction

验收：A14

- **WHEN** 积分流水包含签到获得、任务获得与接水消费
- **THEN** 收入显示正号，支出显示负号
- **AND** 接水消费显示“接水积分消费”，兑换与抽奖分别显示对应标题

#### Scenario: Score query failure

验收：A14

- **WHEN** 某账号的积分概览或积分流水查询失败
- **THEN** 该账号显示“暂不可用”或失败原因
- **AND** 其他账号继续独立展示，失败卡片不显示为零积分

### Requirement: Water consumption records per account

“接水消费”视图 SHALL 为每个账号展示已完成的饮水账单。只有拥有应用 Token 的账号 SHALL 请求 `/bill/lst-owner?page=n&size=20`（应用 Token）；没有应用 Token 的账号 SHALL 提示“完成设备登录后可查看接水记录”，且不伪造空记录。记录 SHALL 只包含 `type=91`、`cata=6`、`status=3` 的账单（`cata` 缺失时按兼容处理），按 `utime`（缺失时 `ctime`）倒序，并按账单 `id` 去重。每条记录 SHALL 显示设备名称、`MM-dd HH:mm` 时间与总花费。

#### Scenario: Account with app token loads bills

验收：A15

- **WHEN** 账号拥有应用 Token 且账单接口返回多条已完成饮水账单
- **THEN** 只展示完成饮水账单，按时间倒序
- **AND** 每条显示设备名、时间与总花费

#### Scenario: Account without app token

验收：A15

- **WHEN** 账号没有应用 Token
- **THEN** 该账号卡片提示完成设备登录后可查看接水记录
- **AND** 不请求账单，也不显示“暂无记录”的空态

#### Scenario: Non-water or unfinished records

验收：A15

- **WHEN** 账单列表包含未完成、非饮水类目或其他类型的记录
- **THEN** 这些记录不出现在接水消费中

### Requirement: Payment breakdown is verified on detail

账单列表 SHALL 先显示总花费；用户展开支付明细时，应用 SHALL 请求 `/bill/view-full?id=<billId>`（应用 Token）。明细 SHALL 校验返回账单 `id`、`type=91`、`cata=6`、`status=3`，并展示：总花费 = 钱包 `payment` + 积分抵扣 `discount`（仅 `promo.type=4`）；钱包部分再拆分为礼品金 `mk.olGift` 与其他金额支付。金额非有限、为负或礼品金大于钱包金额时 SHALL 显示错误并允许重试，不得展示错误金额。列表 `payment` 为零但明细存在积分抵扣时，总花费 SHALL 以明细为准。

#### Scenario: Mixed wallet gift and score

验收：A16

- **WHEN** 明细包含礼品金 `¥0.05`、钱包支付 `¥0.12`、积分抵扣 `200` 点
- **THEN** 总花费显示 `¥0.37`
- **AND** 分别显示礼品金 `¥0.05`、其他金额 `¥0.12`、积分抵扣 `200 积分 · ¥0.20`

#### Scenario: Score-only settlement

验收：A16

- **WHEN** 列表账单 `payment=0`，明细 `promo.type=4` 且 `discount=0.32`
- **THEN** 总花费显示 `¥0.32`
- **AND** 不显示为 `¥0.00`

#### Scenario: Invalid detail amount

验收：A16

- **WHEN** 明细金额非有限、为负或礼品金大于钱包金额
- **THEN** 显示金额异常提示与重试入口
- **AND** 不使用异常金额渲染总花费

### Requirement: Account records paginate and summarize

每个账号的账单 SHALL 按每页 20 条分页加载；加载更多 SHALL 按 `id` 去重追加，末页 SHALL 隐藏加载更多。每页返回条数少于 20 时 SHALL 视为末页。每个账号 SHALL 基于已加载记录显示今日、本月、本年的花费与估算水量，并明确标注“仅统计已加载记录”；未加载成功时 SHALL 以 `--` 占位，不显示推测的零值。

#### Scenario: Load more across pages

验收：A17

- **WHEN** 第一页返回 20 条且第二页返回部分记录
- **THEN** 记录去重后追加，统计随已加载记录更新
- **AND** 第二页少于 20 条后不再显示加载更多

#### Scenario: Duplicate bill across pages

验收：A17

- **WHEN** 相邻分页返回相同 `id`
- **THEN** 只保留一条，统计不重复累计

#### Scenario: Per-account summary before load

验收：A17

- **WHEN** 某账号账单尚未加载成功
- **THEN** 该账号今日/本月/本年统计显示 `--`
- **AND** 不提前显示 `¥0.00`

### Requirement: Records stay isolated and states are explicit

所有积分与账单请求 SHALL 绑定发起时的账号标识与 Token。账号切换后，旧账号在途响应 SHALL NOT 写入当前页面。记录页 SHALL 区分加载中、空记录、查询失败、Token 失效与缺少应用 Token；查询失败 SHALL 提供重试入口，且不得渲染成“暂无记录”。

#### Scenario: Account switches during load

验收：A18

- **WHEN** 记录页加载过程中切换当前账号
- **THEN** 旧账号的响应被丢弃
- **AND** 页面只展示新账号或重新发起的请求结果

#### Scenario: Token expired

验收：A18

- **WHEN** 积分或账单接口返回 Token 失效
- **THEN** 对应账号显示登录失效与重新检测/登录提示
- **AND** 不把失效响应当成空记录

### Requirement: Records layout stays readable

记录页 SHALL 在浅色、深色、紧凑布局和大字号下保持可读，不溢出可用宽度。积分正负、失败提示与操作按钮 SHALL 保持可辨认；关键交互 SHALL 提供稳定 Key 供测试定位。

#### Scenario: Compact and large text

验收：A18

- **WHEN** 页面以 320×568 和 1.3 倍文字缩放渲染
- **THEN** 账号卡片、积分流水与账单行不出现布局溢出
- **AND** 关键文字仍可辨认

#### Scenario: Dark mode

验收：A18

- **WHEN** 系统处于深色模式
- **THEN** 卡片、文字与状态色使用深色主题且对比度可读
