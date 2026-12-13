---
generated_from_state_version: 8
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-13T03:06:48.447Z
- 摘要: 全部 7 项验收通过：-21 可操作提示、未知/网络失败诊断弹窗、脱敏复制文本、最近 5 条本机记录与设置入口、同账号 appToken 一次性回退、回退失败记录两次尝试、导入身份校验均已实现并有测试证据。全量 417 个测试通过，静态检查无新增问题。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | 开始接水返回服务端码 `-21` 时，界面显示标题为「设备登录未被接受」的对话框，正文给出检查 Token 是否填反、在官方 App 重新登录后重新导入或改用短信登录的可操作指引；原始服务端文案出现在诊断文本中。 | drinkFailurePrompt 对 code -21 返回标题「设备登录未被接受」和检查 Token 填反/官方 App 重登/短信登录指引；原始服务端文案作为 attempt.message 进入诊断文本。组件测试同时断言弹窗、指引与复制内容。 |
| A2 | passed | brief.md | 开始或结算发生未知服务端码或网络异常时，界面提供带「复制诊断信息」的失败对话框；已知支付拒绝码和登录过期仍沿用现有提示。 | 未知码 -100 与网络异常（transportError、code 为空）均弹出带「复制诊断信息」的对话框；-52 仍走 snackbar（round 5 测试）；-99 登录过期分支保持原有 warning snackbar。 |
| A3 | passed | brief.md | 复制出的诊断文本包含时间、操作、端点、服务端码、HTTP 状态（若取得）、App 版本、平台、账号/设备标识后 4 位、Token 长度与首尾各 4 位、是否存在 `appToken`；不包含完整 Token。 | toText 包含时间、操作+端点、App 版本+平台、账号/设备后 4 位、appToken present/absent+identity、回退结果，以及每次尝试的 Token 指纹（len + 首尾 4 位）、HTTP 状态、业务码、服务端信息、网络错误；测试断言复制文本不含完整主 Token、appToken、手机号。 |
| A4 | passed | brief.md | 诊断记录在本机保留最近 5 次设备失败，重启后仍可读取；成功操作不会覆盖最近的失败记录；设置页可查看、复制和清空。 | DiagnosticLog 上限 5、新实例可读、可清空、坏数据降级为空的测试通过；代码检查确认 record 只在 _fail 失败路径调用，成功操作不会覆盖；设置页入口支持查看/复制全部/清空，空状态有提示。 |
| A5 | passed | brief.md | `-21` 且存在 `appToken` 时，先探测 `appToken`：有效且 uid（uid 缺失时用手机号）与主 Token 一致才用它重试一次 `dev/start`；身份不一致、无法核验或探测失败时不重试。 | 仅 code == -21、account 存在、appToken 非空且不同于主 Token 时调用 probeToken；uid 双方非空按 uid，否则按数字归一化手机号；matched 才用 authToken 重试一次。mismatched（其他 uid）测试确认不重试且不出第二请求；rateLimited 记 unverifiable、其他失败记 invalid，代码路径均不进入重试。 |
| A6 | passed | brief.md | 回退成功时进入正常接水流程；回退失败时展示同一可操作提示，诊断文本记录两次尝试及其结果。 | matched 且重试成功时 isDrinking 为 true 并提示「开始接水」，测试通过；重试失败时复用 -21 提示弹窗，复制文本含「尝试 1 主 Token」「尝试 2 应用 Token」「回退: failed」及第二次服务端信息。 |
| A7 | passed | brief.md | 导入 qlife 三字段输入时，`appToken` 与主 Token 身份不一致则丢弃并提示，不会在后续设备操作中被使用。 | TokenImportResolver 以 uid 优先、手机号兜底核验 main/app 身份；不一致或无法核验时丢弃 appToken 并给出 notice，测试覆盖同 uid 保留、手机号兜底保留、错账号丢弃、无法核验丢弃。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 | 验收项 | 执行原因 |
| --- | --- | --- | --- | --- |
| fvm flutter analyze | passed | 在 /Users/tune/Develop/GitHub/drink_798 执行：fvm flutter analyze → 1 issue found，仅有改动前已存在的 constant_identifier_names info（lib/core/services/drink_api_signer.dart:107 LOGIN_SALT）；本次改动相关文件无 warning/error。 | A1, A2, A3, A4, A5, A6, A7 | 验收时重跑，确认候选实现与测试仍无新增静态问题。 |
| fvm flutter test（全量） | passed | 在 /Users/tune/Develop/GitHub/drink_798 执行：fvm flutter test → 00:14 +417: All tests passed! | A1, A2, A3, A4, A5, A6, A7 | 验收时重跑全量测试，基于当前候选工作树而非复用 Build 阶段日志。 |
| 首页失败弹窗与诊断入口组件测试 | passed | test/features/home/home_page_ui_test.dart：120 个测试通过。覆盖 -21 弹窗与操作指引、复制后「已复制」、无 appToken 直接解释、身份不一致不重试、同身份重试成功进入接水、重试失败记录两次尝试、未知码与网络异常弹窗、设置「故障诊断」查看/复制/清空及空状态；复制文本断言不含完整 Token/appToken/手机号。 | A1, A2, A3, A4, A5, A6 | — |
| 诊断日志单元测试 | passed | test/core/services/diagnostic_log_test.dart：文本字段完整、JSON 往返、最近 5 条保留、实例重建后仍可读取、清空、损坏存储安全降级、复制文本按新到旧排序；断言文本不含完整 Token。 | A3, A4 | — |
| Token 导入身份校验测试 | passed | test/core/services/token_import_resolver_test.dart：同 uid 保留 appToken、uid 缺失时按手机号一致保留、身份不一致丢弃并提示、无法核验丢弃。 | A7 | — |
| 脱敏指纹单元测试 | passed | test/core/utils/account_display_test.dart：tokenFingerprint 输出长度与首尾 4 位，空 Token 为 empty；maskIdentifier 仅保留后 4 位，短值与空值全遮蔽。 | A3 | — |
| 设备请求结果上下文测试 | passed | test/core/services/drink_api_service_request_test.dart：start/stop/setUseScore 结果携带端点与 HTTP 状态；authToken 仅覆盖本次请求且不改变当前登录态；网络异常保留端点并给出连接错误描述。 | A2, A3, A5 | — |
| App 版本常量测试 | passed | test/core/app_info_test.dart：AppInfo.version/build 与 pubspec.yaml 一致，保证诊断文本中的版本可对应当前构建。 | A3 | — |
| 实现核对：仅失败路径写入诊断 | passed | 在 /Users/tune/Develop/GitHub/drink_798 检查 lib/features/home/ 下所有 _diagnostics.record/.record( 调用：仅 home_controller.dart:1135 的 _fail 内一处；成功开始/结算不会写入或覆盖失败记录。 | A4 | — |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- fvm flutter analyze: passed — 在 /Users/tune/Develop/GitHub/drink_798 执行：fvm flutter analyze → 1 issue found，仅有改动前已存在的 constant_identifier_names info（lib/core/services/drink_api_signer.dart:107 LOGIN_SALT）；本次改动相关文件无 warning/error。
- fvm flutter test（全量）: passed — 在 /Users/tune/Develop/GitHub/drink_798 执行：fvm flutter test → 00:14 +417: All tests passed!
- 首页失败弹窗与诊断入口组件测试: passed — test/features/home/home_page_ui_test.dart：120 个测试通过。新增/更新覆盖：-21 弹窗标题与操作指引、复制后按钮变为「已复制」且文本含服务端原文、无 appToken 时直接解释、身份不一致不重试、同身份重试成功进入接水、重试失败记录两次尝试、未知码与网络异常弹窗、设置「故障诊断」查看/复制/清空及空状态。复制文本断言不含完整主 Token、appToken 与手机号。
- 诊断日志单元测试: passed — test/core/services/diagnostic_log_test.dart：文本字段完整、JSON 往返、最近 5 条保留、实例重建后仍可读取、清空、损坏存储安全降级、复制文本按新到旧排序；断言文本不含完整 Token。
- Token 导入身份校验测试: passed — test/core/services/token_import_resolver_test.dart：同 uid 保留 appToken、uid 缺失时按手机号一致保留、身份不一致丢弃并提示、无法核验丢弃。
- 脱敏指纹单元测试: passed — test/core/utils/account_display_test.dart：tokenFingerprint 输出长度与首尾 4 位，空 Token 为 empty；maskIdentifier 仅保留后 4 位，短值与空值全遮蔽。
- 设备请求结果上下文测试: passed — test/core/services/drink_api_service_request_test.dart：start/stop/setUseScore 结果携带端点与 HTTP 状态；authToken 仅覆盖本次请求且不改变当前登录态；网络异常保留端点并给出连接错误描述。
- App 版本常量测试: passed — test/core/app_info_test.dart：AppInfo.version/build 与 pubspec.yaml 一致，保证诊断文本中的版本可对应当前构建。
- 已知限制: 未在真实受影响用户环境或真实 -21 响应上复现；触发路径与文案由单元/组件测试覆盖，真实服务端接受 appToken 回退与否仍以线上返回为准。
- 已知限制: brief 的范围表把 appToken 探测列在 account_service.dart，实际实现放在 HomeController 的一次性回退流程中，以便与本次 dev/start 重试保持原子；行为与验收 A5/A6 一致。
- 已知限制: 诊断只保存在本机 SharedPreferences，不自动上报；需要用户主动复制反馈。

## 阻塞项

_无。_

## 风险与跳过的工作

- 没有真实受影响用户环境或真实 -21 响应，「appToken 回退在线上是否被服务端接受」只能由后续用户反馈验证；失败时会保留两次尝试的诊断信息。
- brief 的范围表把 appToken 探测列在 account_service.dart，实际探测与一次性重试放在 HomeController；两者行为与约束一致，没有改变用户可见结果，但文件落点与计划不同。
- rateLimited / invalid 的 appToken 分支由代码路径保证不重试，暂无专门的组件测试（现有组件测试覆盖 matched 与 mismatched），不影响验收结论。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 全部 7 项验收通过：-21 可操作提示、未知/网络失败诊断弹窗、脱敏复制文本、最近 5 条本机记录与设置入口、同账号 appToken 一次性回退、回退失败记录两次尝试、导入身份校验均已实现并有测试证据。全量 417 个测试通过，静态检查无新增问题。 | 2026-12-13T03:06:48.447Z |



## 结论

全部 7 项验收通过：-21 可操作提示、未知/网络失败诊断弹窗、脱敏复制文本、最近 5 条本机记录与设置入口、同账号 appToken 一次性回退、回退失败记录两次尝试、导入身份校验均已实现并有测试证据。全量 417 个测试通过，静态检查无新增问题。
