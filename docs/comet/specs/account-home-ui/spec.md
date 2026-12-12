# account-home-ui Specification

## Purpose

定义应用首页与账号管理的可见结构：首页直接暴露当前账号入口与接水状态，账号管理提供手机号与 Token 两种添加入口，并以独立卡片区分每个账号；同时压缩首页顶部与余额条占用的高度，把空间留给设备列表，不改变账号存储、导入解析、设备选择或结算行为。

## Requirements

### Requirement: Home exposes the current account entry

已登录用户的首页 SHALL 在右上角展示当前账号入口，使用账号头像或显示名首字，并 SHALL 在账号过期时给出可见状态标记。点击入口 SHALL 打开账号管理页。入口 SHALL 与顶部状态胶囊、设置入口同时存在，不增加额外垂直高度。

#### Scenario: Tap the account entry

验收：A1

- **WHEN** 已登录用户打开首页
- **THEN** 右上角显示当前账号头像或首字
- **AND** 点击后打开账号管理页

#### Scenario: Expired account is marked

验收：A1

- **WHEN** 当前账号状态为已过期
- **THEN** 账号入口显示可见的过期状态标记
- **AND** 点击仍可进入账号管理页处理账号

#### Scenario: Switch to another account

验收：A5

- **WHEN** 用户在账号管理页选择另一个账号
- **THEN** 应用把该账号设为当前账号并重建首页
- **AND** 首页后续展示新账号的数据，不保留旧账号的余额、用水与设备状态

### Requirement: Account management offers phone and token add

账号管理页 SHALL 在顶部固定展示“添加账号”区域，同时提供“手机号登录”和“导入 Token”两个入口。手机号登录 SHALL 复用现有短信登录与账号保存流程；从账号管理发起并成功登录后 SHALL 返回账号管理页、刷新列表并把新账号标记为当前。Token 导入 SHALL 保留单条/批量、格式解析、平台与归属校验、去重合并和逐行错误提示。

#### Scenario: Both add methods are visible

验收：A2

- **WHEN** 用户打开账号管理页
- **THEN** 顶部同时显示“手机号登录”和“导入 Token”
- **AND** 两个入口在有账号和无账号时都可用

#### Scenario: Add by phone returns to account management

验收：A3

- **WHEN** 用户从账号管理发起手机号登录并成功
- **THEN** 页面回到账号管理并刷新列表
- **AND** 新账号出现在列表中并标记为当前

#### Scenario: Cancel phone login

验收：A3

- **WHEN** 用户从账号管理发起手机号登录后取消或返回
- **THEN** 账号列表保持不变
- **AND** 当前账号不变

#### Scenario: Token import keeps current behavior

验收：A2

- **WHEN** 用户从“导入 Token”提交单条或多条输入
- **THEN** 账号按现有规则解析、校验、去重并保存
- **AND** 成功、重复和失败继续使用现有提示

#### Scenario: Empty account list

验收：A6

- **WHEN** 账号列表为空
- **THEN** 页面显示空态卡片
- **AND** 空态中仍能看到手机号登录与导入 Token 两个入口

### Requirement: Account list uses distinct cards

账号管理页 SHALL 为每个账号渲染独立卡片，卡片 SHALL 具有可见表面、描边和圆角。卡片 SHALL 展示账号名或手机号、掩码 Token、当前/有效/过期状态，并保留复制、重命名、检测、删除操作。当前账号 SHALL 有明显高亮；非当前账号 SHALL 可点击切换。

#### Scenario: Account card boundary

验收：A4

- **WHEN** 账号列表有多个账号
- **THEN** 每个账号占一张独立卡片，卡片与页面背景有可见边界
- **AND** 每张卡片显示账号名或手机号、掩码 Token 和状态

#### Scenario: Current account highlight

验收：A5

- **WHEN** 列表中存在当前账号
- **THEN** 当前账号卡片使用明显不同于其他卡片的底色、描边或徽章
- **AND** 非当前账号仍可点击切换

#### Scenario: Account actions remain available

验收：A4

- **WHEN** 用户查看任一账号卡片
- **THEN** 复制、重命名、检测和删除操作仍可从该卡片触发
- **AND** 删除前仍要求确认

#### Scenario: Dark mode and compact layout

验收：A10

- **WHEN** 账号管理页在深色模式或紧凑尺寸下渲染
- **THEN** 卡片表面、文字与状态徽章保持可读
- **AND** 文字对比度不低于首页现有下限

### Requirement: Home status becomes a compact top-left pill

首页 SHALL 在顶部左侧使用紧凑状态胶囊展示“准备就绪”或“正在接水中”，替代原“智能饮水”标题区，并 SHALL 移除原大状态卡。接水中时胶囊 SHALL 使用强调色并保留可见动画与进度提示；结算或结束后 SHALL 恢复空闲状态。背景气泡动画 SHALL 继续随接水状态出现。

#### Scenario: Idle status

验收：A7

- **WHEN** 首页处于空闲状态
- **THEN** 左上角胶囊显示“准备就绪”
- **AND** 页面不再渲染原大状态卡

#### Scenario: Drinking status keeps animation

验收：A7

- **WHEN** 用户开始接水
- **THEN** 左上角胶囊显示“正在接水中”并使用强调色
- **AND** 顶部保留细进度条或等价动画，背景气泡继续显示
- **AND** 结算后恢复“准备就绪”并移除进度提示

#### Scenario: Top bar fits compact screens

验收：A8

- **WHEN** 首页以 320×568 和 1.3 倍字号渲染
- **THEN** 状态胶囊、账号头像和设置入口不溢出
- **AND** 刷新入口不再占用顶部空间

### Requirement: Balance strip is compact

首页钱包与积分条 SHALL 降低高度与内边距。积分点数和 `≈¥` 金额 SHALL 优先在同一行展示；可用宽度不足时金额 SHALL 换行到下一行，而不是截断或溢出。钱包或积分未知时 SHALL 继续以 `--` 占位，不显示推测金额。

#### Scenario: Inline score amount

验收：A9

- **WHEN** 首页在常规宽度展示已加载的钱包与积分
- **THEN** 积分点数与 `≈¥` 金额在同一行
- **AND** 余额条高度低于改动前

#### Scenario: Narrow width wraps

验收：A9

- **WHEN** 首页以 320×568 和 1.3 倍字号展示余额
- **THEN** 积分金额换行到下一行
- **AND** 余额条不出现溢出

#### Scenario: Unknown values stay placeholders

验收：A9

- **WHEN** 钱包或积分查询失败或尚未返回
- **THEN** 对应值显示 `--`
- **AND** 不显示 `≈¥` 推测金额

### Requirement: Settings keeps account and refresh access

设置弹层 SHALL 继续提供账号管理入口，并 SHALL 新增“刷新设备”入口，使顶部不再需要刷新按钮。从设置进入的账号管理 SHALL 与顶部头像进入的是同一页面和行为。

#### Scenario: Settings account entry

验收：A12

- **WHEN** 用户打开设置弹层并选择账号管理
- **THEN** 打开同一个账号管理页
- **AND** 当前账号、卡片与添加方式保持一致

#### Scenario: Refresh from settings

验收：A12

- **WHEN** 用户从设置弹层选择刷新设备
- **THEN** 首页重新加载设备列表
- **AND** 顶部栏保持状态胶囊、账号头像和设置三项

### Requirement: Existing account and home behavior is preserved

本次 UI 调整 SHALL NOT 改变账号导入解析、平台与归属校验、去重合并、失效分级、按账号设备偏好隔离、余额与用水历史接口、设备选择或结算行为。既有相关测试 SHALL 保持通过。

#### Scenario: Account behaviors remain unchanged

验收：A11

- **WHEN** 用户导入、切换、重命名、复检或删除账号
- **THEN** 现有账号存储与状态规则保持不变
- **AND** 过期账号仍只标记不删除

#### Scenario: Home data remains scoped

验收：A11

- **WHEN** 用户切换账号后回到首页
- **THEN** 余额、用水卡与设备列表使用新账号数据
- **AND** 旧账号的在途响应不会写回
