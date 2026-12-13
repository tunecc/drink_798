# 目标

让 token 从导入到使用的整条链路都能识别并使用“平台”：

- 用户粘贴 `手机号#主token#appToken`（或单个 token）时，应用自动判断每个 token 属于“积分登录（主 token）”还是“设备登录（appToken）”，放入正确槽位，不依赖书写顺序。
- 手机号短信登录可以选择“设备登录”或“积分登录”，结果写入对应槽位；同一手机号再次登录另一平台时合并到同一账号。
- 积分明细使用主 token，接水消费、钱包、充值、积分兑换使用 appToken；缺少某一平台时给出明确提示并保持另一平台可用。

# 范围

## 目录结构

- `lib/core/models/account.dart`：新增 token 平台枚举与探测结果字段；账号模型继续用 `token` 表示主 token、`appToken` 表示设备 token。
- `lib/core/services/token_import_parser.dart`：忽略空行和以 `#` 开头的注释/表头行；保留单 token 与 `手机号#主token#appToken` 解析。
- `lib/core/services/drink_api_service.dart`：
  - 探测 token 时同时识别平台（`/acc/score/mission-lst` 的 `stype` 交集，`{1}`=设备、`{5}`=积分、无法判定=unknown）；
  - 短信验证码与登录请求按平台选择请求头和签名；
  - 保存当前会话时区分主 token 与 appToken。
- `lib/core/services/token_import_resolver.dart`：按探测出的平台分配主/app 槽位，校验同一账号，合并已有账号，逐行提示自动调整、无效、重复和归属冲突。
- `lib/core/services/account_service.dart`：导入、手机号登录合并、重新检测时纠正槽位；当前会话优先使用主 token，没有主 token 时回退 appToken。
- `lib/features/login/login_controller.dart`、`lib/features/login/login_page.dart`：手机号登录增加“设备登录 / 积分登录”选择，发送短信与登录使用对应平台，成功提示说明还缺少哪个平台。
- `lib/features/account/account_controller.dart`、`lib/features/account/account_page.dart`：导入和重新检测结果展示平台纠正与槽位提示。
- `lib/features/records/score_records_controller.dart`、`lib/features/wallet/wallet_controller.dart`：确认主 token 取积分、appToken 取账单/钱包；缺少 appToken 时提示补充设备登录，不用主 token 冒充。
- `test/core/models/`、`test/core/services/`、`test/features/login/`、`test/features/account/`、`test/features/records/`、`test/features/wallet/`：覆盖解析、平台识别、槽位分配、手机号登录合并、记录/钱包 token 使用和错误提示。

## 关键决定

- D1：平台识别以 `/acc/score/mission-lst` 返回的 `data.missions[].stype` 交集为准；只剩 `{1}` 判为设备 token，只剩 `{5}` 判为积分 token。接口失败、字段缺失或交集冲突判为 unknown。
- D2：导入时优先信任自动识别结果；unknown 时才按行内位置（第 2 段=主 token、第 3 段=appToken）放置，并提示“用途无法确认”。自动识别与填写位置冲突时自动纠正并提示。
- D3：手机号登录必须选择平台。设备登录使用官方 iOS 3.1.9 登录身份（`VersionCode 3.1.9`、不发送 `ApplicationType`），积分登录使用 `ApplicationType 1,5` / `VersionCode 2.0.178` / `WaterWidget/5.4.4`；两者使用各自已验证的登录签名固定串。切换平台会作废已发送的短信验证码并刷新图形验证码。
- D4：两个平台各自需要一次短信验证码；同一手机号（或同一 uid）第二次登录另一平台时合并到同一账号并保留已有槽位，不新建重复账号。
- D5：主 token 只写入 `token`，appToken 只写入 `appToken`；积分概览与积分明细使用主 token（缺失时可用 appToken 回退），账单、钱包、充值、兑换只使用 appToken。
- D6：以 `#` 开头的行视为注释/表头并跳过；空白行跳过；单个 token 也做平台识别。
- D7：一条导入行中至少一个 token 有效即可保存；无效的一方按行提示丢弃。两个有效 token 归属不同账号时整行拒绝，避免写出混合身份。
- D8：账号管理“重新检测”会同时识别现有槽位的平台；发现主 token 实为设备 token（或 appToken 实为积分 token）且目标槽为空时自动换槽并提示。

# 非目标

- 不修改积分、计费、结算、支付金额或兑换规则。
- 不实现自动注册、自动获取短信验证码或绕过短信验证。
- 不把 token、手机号或测试凭据写入仓库、日志或外部服务。
- 不主动调用真实充值、兑换或设备启停；真实短信登录和真机支付仍由用户验收。
- 不改变首页、记录页和钱包页的既有视觉结构，只补充平台相关的状态文案。

# 验收示例

- A1：导入包含表头 `# 13800138000#你的主token#你的appToken` 和数据行 `13900000000#<主token>#<appToken>` 时，表头被忽略，数据行成功保存，且不出现“格式无效”。
- A2：同一账号的两个 token 在行内顺序写反（第 2 段是设备 token、第 3 段是积分 token）时，导入仍把设备 token 放入 `appToken`、积分 token 放入 `token`，并提示已自动调整位置。
- A3：只粘贴一个 token 时，应用探测其平台：设备 token 保存到 `appToken`，积分 token 保存到 `token`；无法判定时按主 token 保存并提示用途未确认。
- A4：一条导入行的两个有效 token 分别属于不同账号时，该行不保存，并提示两条登录信息不属于同一账号。
- A5：一条导入行中一个 token 无效/过期、另一个有效时，有效 token 按平台保存，无效一方被丢弃并给出行级提示。
- A6：导入成功后，账号管理卡片能显示该账号已有“主 token / 设备 token”状态；重复导入完全相同的 token 不新建账号。
- A7：手机号登录页提供“设备登录”和“积分登录”选择；设备登录成功后新账号或合并账号的 `appToken` 正确，积分登录成功后 `token` 正确。
- A8：同一手机号先设备登录、再积分登录（或相反顺序）后，账号列表只有一个账号，两个槽位分别保留正确 token。
- A9：只完成设备登录时，积分与消费记录页的积分数据可用 appToken 回退获取，钱包与充值可用；只完成积分登录时，钱包页提示需要完成设备登录且不发送钱包/充值/兑换请求。
- A10：积分概览/积分明细请求使用主 token（`ApplicationType 1,5`），账单/钱包/充值/兑换请求使用 appToken（`ApplicationType 1,1`、`VersionCode 3.1.9`）。
- A11：账号重新检测发现 token 槽位错误时自动纠正并提示；目标槽已有另一 token 时不覆盖，提示用户先处理冲突。
- A12：切换登录平台会重置已发送短信状态并刷新图形验证码，避免用旧平台验证码登录新平台。
- A13：现有单 token 导入、批量导入、无效行提示、手机号登录和账号切换行为保持兼容，不因平台识别出现回归。
- A14：所有新增/修改逻辑有单元或组件测试覆盖；`fvm flutter analyze` 与 `fvm flutter test --no-pub` 通过。
