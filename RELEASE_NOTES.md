**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.2/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.2/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- **彻底修复 XBoard / V2Board 订阅导入「删除空测速组后没有可用代理节点」**：修正订阅请求的 `User-Agent` 上报真实内置核心版本（`HiddifyNext/5.9.15` 与 `sing-box 1.13.0`），避免服务端将 RelayDeck `0.4.x` 误判为旧版客户端从而过滤掉全部 VLESS / Reality / Hysteria2 / TUIC / AnyTLS 节点；同时新增 `ClashMeta` 与 `v2rayN` 自动回退拉取机制，即使机场 `sing-box` 模板异常也能无缝导入。
- **大幅提速「一键优选节点」**：将串行 5 节点 × 1 MiB 双向测速重构为基于核心原生并发的 Top-3 并行批量测速（下载 512 KiB / 上传 256 KiB），并收紧延迟早停与超时阈值，仅单个节点下载测通时直接跳过上传测速，整体切换速度提升约 5–8 倍。

可用 SHA256SUMS.txt 核验安装包的完整性。
