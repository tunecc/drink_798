# water-usage Specification

## Purpose

定义应用如何展示用户的用水历史：按当前账号读取已完成的接水账单，合并积分抵扣后展示每次接水的费用与估算水量，并提供今日/本月/本年汇总。数据来自账单列表与积分消费流水，不改变真实计费或结算逻辑。估算水量使用用户当前的预估水量设置（默认 `¥0.16 ↔ 500 ml`，可隐藏或改比例）。

## Requirements

### Requirement: Home page shows today's usage entry

已登录用户的首页 SHALL 展示“今日用水”卡，包含今日用水花费（`¥x.xx`）与按当前估算设置计算的水量（估算关闭时不显示水量）。该卡 SHALL 可点击打开用水历史页。未登录时 SHALL NOT 展示该卡，也 SHALL NOT 因该卡发送账单或积分流水请求。汇总尚未加载或加载失败时，卡片 SHALL 以 `--` 占位，不弹出错误对话框。

#### Scenario: Logged-in home shows today's usage

验收：A1

- **WHEN** 用户已登录，首页成功取得第一页账单与积分流水
- **THEN** 首页显示“今日用水”卡，包含今日花费 `¥x.xx` 与估算水量
- **AND** 点击卡片打开用水历史页

#### Scenario: Logged-out home hides the card

验收：A2

- **WHEN** 用户未登录
- **THEN** 首页不显示“今日用水”卡
- **AND** 不发送账单或积分流水请求

#### Scenario: Home usage query fails

验收：A1

- **WHEN** 已登录但账单查询失败，或无法解析响应
- **THEN** “今日用水”卡保留入口并以 `--` 占位
- **AND** 不弹出错误对话框，首页其余功能继续工作

### Requirement: History page lists completed water bills

用水历史页 SHALL 展示当前账号已完成的接水账单，按发生时间倒序排列。每条记录 SHALL 包含日期时间、设备名称、本次总花费与估算水量（估算关闭时不显示水量）；有积分抵扣时 SHALL 同时展示“积分抵扣”和“钱包支付”构成。记录 SHALL 只包含 `type=91`、`status=3`、`cata=6` 的已完成饮水账单（`cata` 缺失时按兼容处理），按账单 `id` 去重。没有有效发生时间的账单 SHALL NOT 进入列表。

#### Scenario: Multiple completed bills

验收：A3

- **WHEN** 服务端返回多条已完成饮水账单
- **THEN** 页面按时间从新到旧展示记录
- **AND** 每条显示设备名、日期时间、总花费与估算水量

#### Scenario: Non-water or unfinished bills

验收：A3

- **WHEN** 账单列表中包含未完成、非饮水类目或其他类型的记录
- **THEN** 这些记录不出现在用水历史中

#### Scenario: Duplicate bill across pages

验收：A6

- **WHEN** 相邻分页返回相同 `id` 的账单
- **THEN** 列表中只保留一条，不重复累计费用

### Requirement: Usage cost includes score deduction

每条记录的总花费 SHALL 为钱包实付加上积分抵扣，换算固定为 `1000 积分 = ¥1.00`。积分抵扣来自积分消费流水中 `type=107` 的记录，并以 `data.sn` 对齐账单 `id`；同一账单没有对应积分记录时，总花费 SHALL 按钱包实付计算。积分抵扣大于零时，记录 SHALL 显示积分抵扣金额与钱包支付金额；积分流水查询失败时，页面 SHALL 继续展示账单记录，并注明“费用仅含钱包支付”。

#### Scenario: Wallet and score split

验收：A4

- **WHEN** 一条账单钱包实付 `¥0.12`，对应积分消费 200 点
- **THEN** 总花费显示 `¥0.32`
- **AND** 记录显示积分抵扣 `¥0.20` 与钱包支付 `¥0.12`

#### Scenario: Score-only bill

验收：A4

- **WHEN** 一条账单钱包实付为零，对应积分消费 320 点
- **THEN** 总花费显示 `¥0.32`，不因钱包实付为零而显示 `¥0.00`

#### Scenario: No score record for a bill

验收：A4

- **WHEN** 账单存在但积分流水中没有对应 `sn`
- **THEN** 总花费按钱包实付计算，不推断积分抵扣

#### Scenario: Score stream unavailable

验收：A4

- **WHEN** 积分流水查询失败或返回无法解析的响应
- **THEN** 页面仍展示账单记录，费用按钱包实付计算
- **AND** 页面提示积分明细暂不可用、费用仅含钱包支付

### Requirement: Summary covers today, month, and year of loaded records

用水历史页 SHALL 在顶部展示今日、本月、本年的用水花费与估算水量。统计 SHALL 基于当前已加载的记录，按本地时区划分日期边界，并在加载更多或刷新后更新。页面 SHALL 明确标注统计范围（仅统计已加载的记录）。首次成功加载且没有记录时，汇总 SHALL 显示 `¥0.00` 与 `0 ml`（估算关闭时只显示金额）；尚未加载或加载失败时 SHALL 以 `--` 占位。

#### Scenario: Summary follows loaded records

验收：A5

- **WHEN** 第一页加载了今天的 2 条记录和本月的其他记录
- **THEN** 今日、本月、本年汇总按这些记录分别计算
- **AND** 加载更多后汇总包含新增记录

#### Scenario: Empty history

验收：A5

- **WHEN** 账单查询成功且没有任何已完成饮水账单
- **THEN** 页面显示空态
- **AND** 汇总显示 `¥0.00` 与 `0 ml`

#### Scenario: Summary before data arrives

验收：A5

- **WHEN** 页面仍在首次加载
- **THEN** 汇总以 `--` 占位，不提前显示零值

#### Scenario: Local date boundaries

验收：A10

- **WHEN** 一条记录发生在本地时间本月第一天的零点之后
- **THEN** 它计入本月汇总；发生在第一天零点之前的记录不计入本月

### Requirement: Water volume uses the configured estimate ratio

估算水量 SHALL 按当前的预估水量设置换算，默认比例为 `¥0.16 ↔ 500 ml`；用户可隐藏水量或修改金额与水量比例。换算不区分设备，也不读取设备真实流量。不足 1000 ml 时 SHALL 四舍五入到最接近的 10 ml 并以 `ml` 展示；达到 1000 ml 时 SHALL 以 `L` 展示并保留一位小数。估算关闭时 SHALL NOT 展示水量。页面 SHALL 注明水量为估算值；历史记录 SHALL 按当前比例重新估算，实际消费金额 SHALL 保持不变。

#### Scenario: Sub-litre estimate

验收：A11

- **WHEN** 一条记录总花费为 `¥0.16` 且使用默认比例
- **THEN** 估算水量显示 `500 ml`

#### Scenario: Litre estimate

验收：A11

- **WHEN** 一条记录总花费为 `¥1.00` 且使用默认比例
- **THEN** 估算水量显示 `3.1 L`

#### Scenario: Zero cost

验收：A11

- **WHEN** 一条记录总花费为零
- **THEN** 估算水量显示 `0 ml`

#### Scenario: Custom ratio applies to history

验收：A27

- **WHEN** 用户将比例改为 `¥0.20 ↔ 1000 ml`
- **THEN** 历史记录按新比例重新估算水量
- **AND** 记录金额不变

### Requirement: History is scoped to the current account

首页与用水历史页的异步结果 SHALL 绑定发起请求时的账号。账号切换后，旧账号在途响应 SHALL NOT 写入当前页面或首页卡片。未登录或登录态失效时，页面 SHALL NOT 展示其他账号的历史，也不 SHALL 发送新的历史请求。

#### Scenario: Account switches during load

验收：A9

- **WHEN** 历史页加载过程中切换到另一个账号
- **THEN** 旧账号的响应被丢弃
- **AND** 页面不展示旧账号的记录或汇总

#### Scenario: Logged-out history page

验收：A2

- **WHEN** 用户未登录时打开用水历史页
- **THEN** 页面显示登录提示
- **AND** 不发送账单或积分流水请求

### Requirement: History states are explicit and recoverable

用水历史页 SHALL 区分首次加载、空记录、首次加载失败、加载更多失败与刷新失败。首次加载失败 SHALL 提供重试入口；加载更多失败 SHALL 保留已加载记录并允许重试；刷新失败 SHALL 保留已有记录并提示。任何失败状态 SHALL NOT 渲染为“暂无记录”。

#### Scenario: Initial load fails

验收：A7

- **WHEN** 第一页账单查询失败
- **THEN** 页面显示失败原因与重试入口
- **AND** 不显示空态

#### Scenario: Load more fails

验收：A6

- **WHEN** 已加载第一页后，第二页查询失败
- **THEN** 第一页记录继续展示
- **AND** 页面提供重试加载更多的入口

#### Scenario: Pull to refresh

验收：A8

- **WHEN** 用户在历史页下拉刷新
- **THEN** 页面重新加载第一页并替换记录与汇总

#### Scenario: Pagination ends

验收：A6

- **WHEN** 服务端返回的一页少于 20 条账单
- **THEN** 页面不再显示加载更多入口

### Requirement: History layout stays readable

首页“今日用水”卡、汇总卡、记录项与右上角设置入口 SHALL 在浅色、深色、紧凑布局和大字号下保持可读，不溢出可用宽度。新增文字 SHALL 遵循首页现有的文字层级与对比度下限。

#### Scenario: Compact and large text

验收：A12

- **WHEN** 页面以 320×568 的紧凑尺寸和 1.3 倍文字缩放渲染
- **THEN** 卡片与记录项不出现布局溢出
- **AND** 花费与水量文字仍可辨认

#### Scenario: Dark mode

验收：A12

- **WHEN** 系统处于深色模式
- **THEN** 首页卡、汇总卡与记录项使用深色表面与可读墨色
- **AND** 关键文字对比度不低于首页现有下限
