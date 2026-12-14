---
generated_from_state_version: 8
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已完成检查，验证结果已确认**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-14T03:10:52.456Z
- 摘要: 全部四项验收通过。发布解析正负例符合要求；v1.2.1 发布 workflow 成功且两个资产存在，下载 APK 的实际签名证书指纹与期望值一致。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | 当 apksigner 输出 `V2 Signer: certificate SHA-256 digest: fe01…68ac` 时，校验步骤能提取该指纹并判定通过。 | 复验本地发布工作流证书解析逻辑的 V2 Signer 格式输入；期望 SHA-256 指纹能正确提取并匹配。 |
| A2 | passed | brief.md | 当 apksigner 输出 `Signer #1 certificate SHA-256 digest: fe01…68ac` 时，校验步骤同样能提取该指纹并判定通过。 | 复验本地发布工作流证书解析逻辑的 Signer #1 格式输入；期望 SHA-256 指纹能正确提取并匹配。 |
| A3 | passed | brief.md | 当提取到的指纹与期望值不一致，或输出中找不到指纹时，校验步骤以非零状态失败并打印实际值与期望值。 | 负例验证：不匹配指纹返回失败且包含实际与期望指纹；无 SHA-256 指纹时返回失败并报告无法解析。 |
| A4 | passed | brief.md | 修复后重新触发 `v1.2.1` Release build 成功，GitHub Release 同时发布 Android arm64-v8a APK 与 iOS 未签名 IPA；下载的 APK 证书 SHA-256 为 `fe01c5…68ac`。 | GitHub run 49062722538 对修复提交 5fd24c8 结论 success；v1.2.1 正式 Release 已发布 Android arm64-v8a APK 与 iOS unsigned IPA。重新下载 APK 并用 apksigner verify --print-certs 验证，证书 SHA-256 为 fe01c53aeb634375e072d64fb11a2b0f31bf3a5414bf83bc6bbc0be370a268ac，与 brief 期望值一致。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 | 验收项 | 执行原因 |
| --- | --- | --- | --- | --- |
| 本地 apksigner 输出解析正反例 | passed | — | A1, A2, A3 | 验收阶段重新运行临时 Bash 验证：两种格式均通过；错误指纹与缺少指纹均按预期非零失败，输出诊断符合验收要求。 |
| GitHub Release workflow run and assets | passed | — | A4 | 重新调用 gh run view 49062722538，状态 completed、结论 success、headSha 5fd24c8；gh release view v1.2.1 确认正式发布的 APK 和 iOS unsigned IPA 资产。 |
| 下载 APK 实际签名证书 | passed | — | A4 | 重新下载 Release APK，以本机 JDK 21 运行 Android build-tools 36.1.0 apksigner.jar verify --print-certs，证书 SHA-256 为 fe01c53aeb634375e072d64fb11a2b0f31bf3a5414bf83bc6bbc0be370a268ac；下载文件 SHA-256 为 866c1d031cb15254dab5663888ba18400af4e5181ce556b4602dc13d91057805。 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- 本地 apksigner 输出解析模拟: passed — 对 V2 Signer 与 Signer #1 两种输出进行检查，均解析为期望指纹；错误指纹以非零状态失败且显示实际值与期望值；缺少指纹以非零状态失败并报告无法解析。使用临时 Bash 验证脚本，退出码 0。
- GitHub Release workflow run: passed — gh run list --workflow release.yml 确认 run 49062722538（commit 5fd24c8，tag v1.2.1）结论 success；gh release view v1.2.1 确认 APK 与 iOS unsigned IPA 两个资产均已上传。
- 下载 APK 签名证书校验: passed — 下载 Release APK；以本机 Android build-tools 36.1.0/lib/apksigner.jar 和 Gradle 缓存 JDK 21 执行 verify --print-certs。SHA-256 digest 为 fe01c53aeb634375e072d64fb11a2b0f31bf3a5414bf83bc6bbc0be370a268ac，与期望值一致；文件 SHA-256 为 866c1d031cb15254dab5663888ba18400af4e5181ce556b4602dc13d91057805。

## 阻塞项

_无。_

## 风险与跳过的工作

_未报告风险。_

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 全部四项验收通过。发布解析正负例符合要求；v1.2.1 发布 workflow 成功且两个资产存在，下载 APK 的实际签名证书指纹与期望值一致。 | 2026-12-14T03:10:52.456Z |



## 结论

全部四项验收通过。发布解析正负例符合要求；v1.2.1 发布 workflow 成功且两个资产存在，下载 APK 的实际签名证书指纹与期望值一致。
