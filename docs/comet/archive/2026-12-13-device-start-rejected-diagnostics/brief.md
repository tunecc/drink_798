# 目标

处理部分用户遇到的服务端报错「失败：扫码或应用市场下载慧生活798APP」：

1. 让这个失败对用户可理解、可操作，而不是直接透出容易被误解为“第三方客户端不能用”的服务端文案；
2. 在无法复现用户环境的前提下，提供脱敏的故障诊断信息，让用户能一键复制给我们，用于区分 Token 类型、账号来源和服务端返回码等真实原因；
3. 对最可能的成因（设备登录 Token 未被服务端接受）提供一条安全、可核验的自愈路径。

# 背景与已查明事实

## 报错来源

- 首页 `HomeController` 只在“开始接水”和“结算”失败时调用 `_fail`；`drinkFailurePrompt` 会把服务端 `msg` 原样放进标题为「失败」的提示。
  - `lib/features/home/home_controller.dart:49`（`drinkFailurePrompt`）
  - `lib/features/home/home_controller.dart:860`（`startDrinking` 调用 `dev/start`）
  - `lib/features/home/home_controller.dart:886`（`stopDrinking` 调用 `dev/end`）
  - `lib/features/home/home_controller.dart:991`（`_fail` 使用 `result.message`）
- 用户看到的「失败」是本地标题，后半句「扫码或应用市场下载慧生活798APP」是惠生活798服务端返回的 `msg`。
- 同类项目 life-798 的公开 issue 与 PR 已确认：`dev/start` 返回服务端业务码 `-21` 时，就是“设备登录信息未被接受”，服务端文案正是“扫码或应用市场下载慧生活798APP”。
  - https://github.com/nocookies111/life-798/issues/8
  - https://github.com/nocookies111/life-798/pull/7
  - 该 issue 同时记录：读接口能成功，不代表这条 Token 能启动设备；把积分 Token 填到设备登录位置就会触发该提示。

## 本项目的相关缺口

- `DrinkResult` 只保留服务端业务码和文案，没有 HTTP 状态、请求端点、Token 来源等可用于定位的信息；App 也没有任何持久化日志或“复制诊断”入口。
- Token 导入只探测 `ui/app/master`（账号信息，只读），无法确认 Token 是否具备设备控制权限：
  - `lib/core/services/drink_api_service.dart:325`（`probeToken`）
  - `lib/core/services/account_service.dart:103`（导入时的探测）
- 账号模型保存了 qlife 导入格式的第三个字段 `appToken`，但设备请求始终只使用主 Token，`appToken` 从未参与任何请求：
  - `lib/core/models/account.dart:27`
  - `lib/core/services/account_service.dart:335`（`_applyCurrent` 只注入 `account.token`）
- 服务端业务码 `-21` 没有专门映射，因此原样展示了服务端文案：
  - `lib/features/home/home_controller.dart:37`（已知码表只覆盖 -52/-82/-88/-87）

## 仍无法确认、需要用户侧诊断补足的部分

- 受影响用户是短信登录还是 Token 导入；主 Token 是否本身就是设备登录 Token；`appToken` 是否才是可用的设备登录 Token；失败发生在开始还是结算；服务端是否还返回了其他码。

# 关键决定（已确认）

- Q1（交付范围）：提示 + 诊断 + 安全回退。对 `-21` 给出可操作提示；保存并复制脱敏诊断；当服务端明确返回 `-21` 且账号存有经核验属于同一账号的 `appToken` 时，用 `appToken` 重试一次。
- Q2（诊断入口）：失败弹窗 + 设置/账号页入口。关键失败弹出带「复制诊断信息」的对话框；设置侧提供「最近故障」入口，提示消失后仍可取到记录。
- Q3（脱敏边界）：脱敏指纹。不包含完整 Token，只记录 Token 长度与首尾各 4 位、账号/设备标识后 4 位、是否有 `appToken`，以及端点、服务端码、HTTP 状态、App 版本等。

# 范围

## 目录结构

### 修改

- `lib/core/services/drink_api_service.dart`：为设备开始/结算结果补充可诊断的上下文（HTTP 状态、端点、服务端码），提供可指定 Token 的一次性设备开始调用，用于安全回退。
- `lib/features/home/home_controller.dart`：把 `-21` 映射为可操作的本地提示；设备开始/结算失败时写入脱敏诊断；实现 `appToken` 的一次性安全回退。
- `lib/features/home/home_page.dart`：关键失败改为带「复制诊断信息」「关闭」的对话框；设置页增加「最近故障」入口与查看/复制/清空操作。
- `lib/core/services/account_service.dart`：回退前探测 `appToken` 并核验其与主 Token 属于同一账号；身份不一致或无法核验时不回退。
- `lib/core/services/token_import_resolver.dart`：导入时若 `appToken` 与主 Token 身份不一致，则丢弃 `appToken` 并提示；身份可核验且一致时保留。
- `lib/core/utils/account_display.dart`：补充脱敏指纹辅助方法（Token/账号/设备标识）。

### 新建

- `lib/core/services/diagnostic_log.dart`：在本地保存最近 5 次设备操作失败，生成固定格式的可复制脱敏文本；成功操作不覆盖失败记录。
- `lib/core/app_info.dart`：App 版本/构建号常量，供诊断文本使用（不新增依赖）。
- 对应测试文件（单元与组件测试）。

### 不建

- 不新建后端、不上报、不引入日志/遥测/包信息依赖。

# 非目标

- 不改造官方 App 的客户端身份、签名或版本策略；不承诺绕过服务端限制。
- 不实现积分任务、充值、退款等与本次报错无关的能力。
- 不自动切换支付方式，不改变结算级联。
- 不把完整 Token 写入日志、错误提示或复制内容。
- 不替用户判断“第三方客户端一定可用”；若服务端确实拒绝第三方设备控制，提示应如实说明。

# 约束

- 现有请求头契约不变：业务请求只带 `Authorization`、`VersionCode`、`User-Agent`；登录签名规则不变。
- Token 不得出现在普通日志、诊断文本的明文部分；只能提供脱敏指纹（长度 + 首尾各 4 位）。
- 设备操作失败后不得静默重试导致重复扣款；`appToken` 回退必须在服务端明确返回 `-21`、重新探测确认 `appToken` 有效且与主 Token 属于同一账号后，最多执行一次。
- 已知支付拒绝码（-52/-82/-88/-87）和登录过期（-99）保留现有提示方式，不强制弹窗。
- 保持现有测试 seam，避免整体格式化旧文件。

# 验收示例

- 开始接水返回服务端码 `-21` 时，界面显示标题为「设备登录未被接受」的对话框，正文给出检查 Token 是否填反、在官方 App 重新登录后重新导入或改用短信登录的可操作指引；原始服务端文案出现在诊断文本中。
- 开始或结算发生未知服务端码或网络异常时，界面提供带「复制诊断信息」的失败对话框；已知支付拒绝码和登录过期仍沿用现有提示。
- 复制出的诊断文本包含时间、操作、端点、服务端码、HTTP 状态（若取得）、App 版本、平台、账号/设备标识后 4 位、Token 长度与首尾各 4 位、是否存在 `appToken`；不包含完整 Token。
- 诊断记录在本机保留最近 5 次设备失败，重启后仍可读取；成功操作不会覆盖最近的失败记录；设置页可查看、复制和清空。
- `-21` 且存在 `appToken` 时，先探测 `appToken`：有效且 uid（uid 缺失时用手机号）与主 Token 一致才用它重试一次 `dev/start`；身份不一致、无法核验或探测失败时不重试。
- 回退成功时进入正常接水流程；回退失败时展示同一可操作提示，诊断文本记录两次尝试及其结果。
- 导入 qlife 三字段输入时，`appToken` 与主 Token 身份不一致则丢弃并提示，不会在后续设备操作中被使用。

# Open questions

无。
