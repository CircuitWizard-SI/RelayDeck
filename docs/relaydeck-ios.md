RelayDeck 可以先通过 TestFlight 做 iPhone 真机测试。GitHub 的 **RelayDeck iOS** 工作流默认跑模拟器构建和启动检查。打开 `signed` 后会生成签名 IPA，供上传到 App Store Connect。

需要组织 Apple Developer Program 团队、App Store Connect 权限，以及以下注册项：

| 项目 | 值 |
| --- | --- |
| 主应用 ID | `io.github.circuitwizard-si.relaydeck` |
| Packet Tunnel ID | `io.github.circuitwizard-si.relaydeck.HiddifyPacketTunnel` |
| App Group | `group.io.github.circuitwizard-si.relaydeck` |
| 主应用 App Store provisioning profile 名称 | `RelayDeck App Store` |
| 隧道 App Store provisioning profile 名称 | `RelayDeck Packet Tunnel App Store` |

两个 App ID 都需要启用 Network Extensions 的 Packet Tunnel、Personal VPN 和同一个 App Group。用组织团队的分发证书创建上述两个 App Store provisioning profiles，然后在 GitHub 仓库配置 `RELAYDECK_APPLE_TEAM_ID` 变量。用 GitHub Secrets 保存 `APPLE_CERTIFICATE_P12`（Base64 格式）、`APPLE_CERTIFICATE_P12_PASSWORD`，以及 `APPLE_MOBILE_PROVISIONING_PROFILES_TARGZ_BASE64`（两个 .mobileprovision 文件放在压缩包根目录）。勿把私钥和描述文件提交进仓库。

在 App Store Connect 创建 RelayDeck 的应用记录后，构建时填一个还没上传过的 build number。用 Transporter 上传工作流生成的 IPA，等待处理后即可分配给内部测试员。通过内部真机测试检查系统 VPN 授权、订阅导入、切换地区、断线和泄漏检测。外部 TestFlight 测试和 App Store 发布分别提交 Apple 审核。上架前需要 RelayDeck 自己的隐私政策，并按审核指南 5.4 在用户使用 VPN 前展示实际的数据处理说明。
