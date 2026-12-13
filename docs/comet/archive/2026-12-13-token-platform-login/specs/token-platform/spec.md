# token-platform Specification

## Purpose

定义应用如何识别和使用两类登录 token：积分登录的主 token 与设备登录的 appToken。应用在导入、手机号登录、账号重新检测和接口调用中自动识别 token 平台，把凭据放入正确槽位，并让积分记录与资金操作使用各自正确的 token。

## Requirements

### Requirement: Token import ignores comments and parses supported forms

Token 导入 SHALL 跳过空白行和以 `#` 开头的注释/表头行。每一行 SHALL 支持单个 token，或 `手机号#主token#appToken` 三段格式（第三段可为空）。有效数据行 SHALL NOT 因表头行出现格式错误。

#### Scenario: Header line is ignored

验收：A1

- **WHEN** 用户粘贴表头 `# 13800138000#你的主token#你的appToken` 和一条有效数据行
- **THEN** 表头被忽略，数据行成功导入
- **AND** 导入结果不包含“格式无效”错误

#### Scenario: Existing forms stay compatible

验收：A13

- **WHEN** 用户粘贴单个 token、批量 token 或包含无效行的批次
- **THEN** 有效行继续保存，无效行继续给出行级错误
- **AND** 已有账号的合并、去重和切换行为不回归

### Requirement: Import auto-detects token platform

导入 SHALL 通过积分任务列表接口识别每个 token 的平台：任务 `stype` 交集只剩 `{1}` 判为设备 token，只剩 `{5}` 判为积分 token；接口失败、字段缺失或交集冲突判为 unknown。识别结果 SHALL 决定 token 的目标槽位，而不是依赖它在行内的位置。

#### Scenario: Swapped tokens are corrected

验收：A2

- **WHEN** 数据行第 2 段是设备 token、第 3 段是积分 token
- **THEN** 设备 token 保存到 `appToken`，积分 token 保存到 `token`
- **AND** 结果提示登录信息的位置已自动调整

#### Scenario: Bare token is placed by platform

验收：A3

- **WHEN** 用户只导入一个 token
- **THEN** 探测为设备 token 时保存到 `appToken`，探测为积分 token 时保存到 `token`
- **AND** 无法判定时按主 token 保存并提示用途无法确认

### Requirement: Import validates ownership and preserves valid credentials

同一行中的有效 token SHALL 属于同一账号（uid 相同；uid 缺失时手机号相同）。归属不一致时整行 SHALL NOT 保存。只有部分 token 有效时，有效 token SHALL 按平台保存，无效 token SHALL 被丢弃并给出行级提示。重复导入完全相同的 token SHALL NOT 新建账号。

#### Scenario: Mixed-account tokens are rejected

验收：A4

- **WHEN** 一行中的两个有效 token 返回不同 uid 或不同手机号
- **THEN** 该行不写入任何账号
- **AND** 提示两条登录信息不属于同一账号

#### Scenario: One invalid token is dropped

验收：A5

- **WHEN** 一行中主 token 无效、appToken 有效
- **THEN** appToken 保存到对应账号的 `appToken`
- **AND** 行级提示说明主 token 无效且未保存

#### Scenario: Existing account is reused

验收：A6

- **WHEN** 导入的 token 与已保存账号的 uid 或手机号匹配
- **THEN** 合并到该账号并保留其本地 id
- **AND** 完全重复的 token 不产生新账号

### Requirement: Phone login supports both platforms

手机号短信登录 SHALL 允许用户选择“设备登录”或“积分登录”。设备登录 SHALL 使用官方 iOS 3.1.9 登录身份与对应签名；积分登录 SHALL 使用 `ApplicationType 1,5`、`VersionCode 2.0.178` 和对应签名。登录成功后，token SHALL 写入所选平台对应的槽位。

#### Scenario: Device login fills app token

验收：A7

- **WHEN** 用户选择设备登录并完成短信验证
- **THEN** 返回的 token 保存到账号的 `appToken`
- **AND** 若账号已有主 token，该主 token 保持不变

#### Scenario: Points login fills main token

验收：A7

- **WHEN** 用户选择积分登录并完成短信验证
- **THEN** 返回的 token 保存到账号的 `token`
- **AND** 若账号已有 appToken，该 appToken 保持不变

#### Scenario: Switching platform resets the SMS flow

验收：A12

- **WHEN** 用户在已发送短信后切换登录平台
- **THEN** 应用回到第一步、清除已发送状态和短信码
- **AND** 刷新图形验证码

### Requirement: Second platform login merges into the same account

同一手机号或同一 uid 第二次以另一平台登录时，应用 SHALL 合并到已有账号，而不是创建重复账号。两个槽位 SHALL 分别保留各自平台的最新 token。

#### Scenario: Device then points login

验收：A8

- **WHEN** 用户先用手机号完成设备登录，再用同一手机号完成积分登录
- **THEN** 账号列表只有一个该手机号账号
- **AND** `appToken` 与 `token` 都有值

### Requirement: Feature requests use the correct token

积分概览和积分明细 SHALL 优先使用主 token，主 token 缺失时 MAY 使用 appToken 回退。账单、钱包、充值产品和积分兑换 SHALL 只使用 appToken。只有积分登录时，钱包 SHALL 提示需要完成设备登录，并 SHALL NOT 发送资金请求。

#### Scenario: Only device login exists

验收：A9

- **WHEN** 账号只有 appToken
- **THEN** 积分与消费记录页仍能显示积分数据
- **AND** 钱包与充值页可以加载

#### Scenario: Only points login exists

验收：A9

- **WHEN** 账号只有主 token
- **THEN** 钱包页显示需要完成设备登录的提示
- **AND** 不发送钱包、充值产品或兑换请求

#### Scenario: Request headers match the token platform

验收：A10

- **WHEN** 应用请求积分接口或资金接口
- **THEN** 积分接口使用主 token 和 `ApplicationType 1,5`
- **AND** 账单、钱包、充值、兑换接口使用 appToken、`ApplicationType 1,1` 和 `VersionCode 3.1.9`

### Requirement: Account recheck repairs token slots

账号重新检测 SHALL 同时识别现有主 token 与 appToken 的平台。发现主 token 实际是设备 token（或 appToken 实际是积分 token）且目标槽为空时，应用 SHALL 自动换槽并提示。目标槽已有另一 token 时 SHALL NOT 覆盖，并提示冲突。

#### Scenario: Misplaced token is moved

验收：A11

- **WHEN** 账号的主 token 槽保存的是设备 token，且 `appToken` 为空
- **THEN** 重新检测后该 token 移到 `appToken`
- **AND** 账号状态和资料保持一致

#### Scenario: Target slot is occupied

验收：A11

- **WHEN** 发现槽位错误但目标槽已有另一个 token
- **THEN** 不覆盖任何 token
- **AND** 提示用户目标槽已有登录信息

### Requirement: Existing behavior remains compatible

平台识别与手机号登录改动 SHALL 保留现有账号导入、手机号登录、账号切换、积分记录和钱包行为。所有新增逻辑 SHALL 有自动化测试，静态检查与测试命令通过。

#### Scenario: Regression checks pass

验收：A14

- **WHEN** 运行 `fvm flutter analyze` 和 `fvm flutter test --no-pub`
- **THEN** 静态检查无新增错误
- **AND** 全部测试通过
