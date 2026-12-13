---
generated_from_state_version: 6
---

# 验证

## 当前结果

- 结果: **验收通过，需要你确认**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-13T10:58:32.357Z
- 摘要: 接水中保持每秒查询；启动后前 2 次轮询忽略空闲，之后连续 2 次空闲即收起接水态并触发既有结算上报，机器停止后约 2 秒响应；30 分钟上限保留并改为按轮询次数控制。analyze 无问题，574 项测试通过（首页 145 项）。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | App 进入“正在接水中”后，每秒查询一次当前设备状态，不降低现有轮询频率。 | 实现仍为 Timer.periodic(Duration(seconds: 1))；新测试 stopping on the machine clears drinking after two idle polls 在开始后 pump 1 秒并断言 api.statusCalls 增加。 |
| A2 | passed | brief.md | 机器端停止用水后，连续 2 次（间隔 1 秒，约 2 秒内）读到空闲即收起“正在接水中”，显示“准备就绪”，并触发既有结算上报流程。 | 同一测试用 statusQueue [idle(预检), running, running, idle, idle]：3 秒时仍接水（仅 1 次空闲），4 秒时 isDrinking=false、显示“准备就绪”；结算上报启动并泵过窗口。 |
| A3 | passed | brief.md | 开始接水后的 2 秒保护期内读到空闲不收起接水态；保护期结束后连续 2 次空闲才收起，避免启动瞬间状态未切换造成误判。 | startup idle readings do not clear a fresh session 用 [idle, idle, idle, running, running]：启动后前两次空闲被保护期忽略，2 秒时仍接水；随后运行状态保持接水。保护期后连续 2 次空闲由 A2 覆盖。 |
| A4 | passed | brief.md | 单次状态查询失败、设备离线或被禁用时不改变接水态，下一秒继续检测；登录过期或切换设备、账号、退出页面时停止轮询。 | a failing poll keeps the session and retries next second：pollStatusFailure 持续失败 4 秒后 isDrinking 仍为 true 且 statusCalls>1；代码中 isAvailable=false（失败、离线、禁用）只重置 idleCount，不收起接水态。 |
| A5 | passed | brief.md | 保留 30 分钟轮询上限：30 分钟内持续每秒检测，超过上限后停止轮询，与现有行为一致。 | drinking polling stops after 30 minutes：接水中 pump 31 分钟后 statusCalls 固定，再 pump 5 秒不再变化；上限按 1800 次轮询实现。 |
| A6 | passed | brief.md | 接管机器上已运行的设备进入接水态后，同样按每秒检测与连续 2 次空闲收起，且不误发开始请求或结算上报。 | 接管设备测试改为：预检忙碌时 startCalls=0、isDrinking=true；3 秒仍在接水，4 秒收起；未新增开始请求，接管会话的结算上报仍不归属本人。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 |
| --- | --- | --- |
| fvm flutter analyze | passed | 本次验收重跑：No issues found! (ran in 1.0s) |
| fvm flutter test --no-pub | passed | 本次验收重跑：574 项测试全部通过（All tests passed） |
| home page widget tests | passed | 本次验收重跑：home_page_ui_test.dart 145 项全部通过，覆盖 A1–A6 的轮询间隔、快速收起、保护期、失败保持、30 分钟上限与接管路径。 |
| candidate commit | passed | 本地提交 29ad3a4；git status 只剩 Runtime 管理的 comet-state.yaml，无未提交实现改动。 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- fvm flutter analyze: passed — No issues found! (ran in 1.2s)
- fvm flutter test --no-pub: passed — 574 项测试全部通过（All tests passed）
- home page widget tests: passed — test/features/home/home_page_ui_test.dart 145 项通过；新增停止后两次空闲收起（含每秒调用断言）、启动保护期、轮询失败保持、30 分钟停止四项测试；接管设备测试改为 3 秒仍接水、4 秒收起。
- candidate commit: passed — 本地提交 29ad3a4：_startStatusCheck 改为 ticks 计数，startupGraceTicks=2、idleConfirmations=2、maxPollTicks=1800；测试与 brief 同步。
- 已知限制: 尚未真机验证机器端停止到 UI 收起的手感；自动化覆盖 1 秒轮询、保护期、连续 2 次空闲、失败与 30 分钟上限。
- 已知限制: 若开始请求成功但设备状态一直不切换到运行，App 会在约 4 秒（2 次保护 + 2 次确认）后收起接水态。
- 已知限制: 30 分钟上限按轮询次数计算，每秒一次时等价于原有时间上限。

## 阻塞项

- **user**: Verification passed; user acceptance is required before Archive. — next: `await-user`

## 风险与跳过的工作

- 尚未真机验证机器端停止到 UI 收起的手感；自动化覆盖 1 秒轮询、保护期、连续 2 次空闲、失败与 30 分钟上限。
- 若开始请求成功但设备状态一直不切换到运行，App 会在约 4 秒（2 次保护 + 2 次确认）后收起接水态。
- 30 分钟上限按轮询次数计算，每秒一次时等价于原有时间上限。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 接水中保持每秒查询；启动后前 2 次轮询忽略空闲，之后连续 2 次空闲即收起接水态并触发既有结算上报，机器停止后约 2 秒响应；30 分钟上限保留并改为按轮询次数控制。analyze 无问题，574 项测试通过（首页 145 项）。 | 2026-12-13T10:58:32.357Z |



## 结论

接水中保持每秒查询；启动后前 2 次轮询忽略空闲，之后连续 2 次空闲即收起接水态并触发既有结算上报，机器停止后约 2 秒响应；30 分钟上限保留并改为按轮询次数控制。analyze 无问题，574 项测试通过（首页 145 项）。
