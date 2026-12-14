# 目标

修复 `v1.2.1` 发布工作流在「Verify release APK signature」步骤的误判失败，使签名正确的 Android APK 能通过校验并正常发布 v1.2.1。

失败发生在 2026-12-13 的 Release build run（https://github.com/tunecc/drink_798/actions/runs/49061465760）：APK 已成功构建，`apksigner verify --print-certs` 实际输出证书 `fe01c53aeb634375e072d64fb11a2b0f31bf3a5414bf83bc6bbc0be370a268ac`（与 v1.1.0 一致），但校验脚本得到的 `CERT` 为空，随即以「Unexpected APK signing certificate: 」退出 1。

根因：脚本用 `awk -F': ' '/Signer #1 certificate SHA-256 digest/ {print $2}'` 解析。本机 build-tools 36.1.0 的输出是 `Signer #1 certificate SHA-256 digest: ...`，而 GitHub macOS runner 上的 apksigner 输出了 `V2 Signer: certificate SHA-256 digest: ...`；模式不匹配，导致取值为空。这是校验脚本兼容性问题，不是签名本身错误。

# 范围

## 目录结构

### 修改

- `.github/workflows/release.yml`：让证书指纹解析同时兼容 `Signer #1 certificate SHA-256 digest:` 与 `V2 Signer: certificate SHA-256 digest:` 两种 apksigner 输出；解析结果为空时明确失败。保留固定期望指纹 `fe01c5…68ac`，不改签名密钥、Secrets 或构建配置。

## 交付方式

修复提交到 `main` 后，把尚未发布任何产物的 `v1.2.1` tag 更新到修复提交并重新触发 Release build；工作流成功后在 GitHub Release 发布 Android APK 与 iOS 未签名 IPA。若 `v1.2.1` 已存在发布产物，则不做 tag 改写，另走补丁版本。

# 非目标

- 不修改 Android 签名密钥、仓库 Secrets、`android/app/build.gradle.kts` 或版本号。
- 不改动应用业务代码、测试或 CHANGELOG 内容。
- 不降低证书校验强度，也不把校验步骤删除或改成仅打印日志。

# 约束

- 期望证书指纹保持 `fe01c53aeb634375e072d64fb11a2b0f31bf3a5414bf83bc6bbc0be370a268ac`。
- 证书不匹配或无法解析时，工作流必须失败，不能继续发布。

# 验收示例

- 当 apksigner 输出 `V2 Signer: certificate SHA-256 digest: fe01…68ac` 时，校验步骤能提取该指纹并判定通过。
- 当 apksigner 输出 `Signer #1 certificate SHA-256 digest: fe01…68ac` 时，校验步骤同样能提取该指纹并判定通过。
- 当提取到的指纹与期望值不一致，或输出中找不到指纹时，校验步骤以非零状态失败并打印实际值与期望值。
- 修复后重新触发 `v1.2.1` Release build 成功，GitHub Release 同时发布 Android arm64-v8a APK 与 iOS 未签名 IPA；下载的 APK 证书 SHA-256 为 `fe01c5…68ac`。

# Open questions

无。
