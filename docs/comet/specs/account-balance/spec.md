# account-balance Specification

## Purpose

定义应用如何展示与刷新用户的账户资金：钱包余额（元）和积分余额（点数及其现金等值），让用户在水机使用前后都能看到支付级联会动用的资金。数据来自钱包 owner 与账户积分接口，使用当前账号已有的登录凭据。

## Requirements

### Requirement: Home page shows wallet and score balances

用户已登录时，首页 SHALL 展示账户的钱包余额（人民币）和积分余额（使用服务端返回的可用积分 `validScore`）。钱包余额 SHALL 以 `¥x.xx` 展示；积分 SHALL 同时展示积分点数与其现金等值。余额 SHALL 使用当前账号已有凭据从钱包 owner 与账户积分接口获取，展示 SHALL 遵循首页现有的表面、层级与对比度规则。用户未登录时，首页 SHALL NOT 展示任何余额值，也不发送余额请求。

#### Scenario: Balances shown for a logged-in user

- **WHEN** 已登录用户打开首页且钱包与积分查询都成功
- **THEN** 余额条展示钱包余额 `¥x.xx`，以及积分点数和对应的现金等值
- **AND** 钱包与积分两列保持现有布局与视觉层级

#### Scenario: Not logged in

- **WHEN** 没有有效登录
- **THEN** 首页不展示余额条
- **AND** 不发送钱包或积分请求

#### Scenario: Balance query fails

- **WHEN** 已登录时钱包或积分查询失败，或返回无法解析的响应
- **THEN** 失败的一侧显示 `--` 占位，不用错误金额代替
- **AND** 不弹出错误对话框，首页其余功能继续工作

### Requirement: Score balance shows its cash equivalent

积分列 SHALL 在积分点数下方展示按固定比例换算的现金等值：`1000 积分 = ¥1.00`。金额 SHALL 以 `≈¥` 前缀和两位小数展示，按分四舍五入。积分点数为 0 时 SHALL 显示 `≈¥0.00` 并保留该列；积分未知时 SHALL 只显示 `--`，不得显示金额。该换算 SHALL NOT 改变积分点数本身、钱包余额或服务端结算逻辑。

#### Scenario: Score with a fractional yuan value

- **WHEN** 可用积分为 2380
- **THEN** 积分列显示 2380，并在下方显示 `≈¥2.38`

#### Scenario: Zero score

- **WHEN** 可用积分为 0
- **THEN** 积分列显示 0 和 `≈¥0.00`
- **AND** 该列不会因为金额为 0 而隐藏

#### Scenario: Unknown score

- **WHEN** 积分查询失败或积分值未知
- **THEN** 积分列显示 `--`
- **AND** 不显示 `≈¥` 金额，钱包列保持自己的状态

#### Scenario: Rounding to cents

- **WHEN** 可用积分为 999
- **THEN** 金额等值显示 `≈¥1.00`

#### Scenario: Layout stays readable

- **WHEN** 首页以深色模式或紧凑布局渲染余额条
- **THEN** 积分点数与金额等值都保持可读，不溢出可用宽度
- **AND** 新的金额行遵循首页现有文字层级与对比度下限

### Requirement: Balances refresh after settlement

一次用水会话结算完成后，系统 SHALL 重新获取钱包与积分余额，使展示值反映结算造成的扣减，积分金额等值随之更新。

#### Scenario: Balances update after a session ends

- **WHEN** 一次用水会话结算完成（手动结束或空闲检测）并上报账单
- **THEN** 钱包余额、积分点数与积分金额等值都刷新为服务端状态

#### Scenario: Refresh failure after settlement

- **WHEN** 结算后的余额刷新失败
- **THEN** 保留之前展示的值，不弹出错误对话框
