**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.1/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.1/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- **修复机场订阅空测速组导入失败**：支持在核心解析前自动清理 sing-box JSON 与 Clash / Mihomo YAML 中的空 `urltest` / `url-test` / `fallback` / `load-balance` 策略组（含带 BOM 与 Base64 封装订阅），将指向空测速组的路由规则安全重定向到可用代理选择器，并在核心仍报 `missing tags` 时按组名迭代剔除或保留全部有效节点兜底导入。
- **设置子页面 UI 全面美化**：重构「通用」「DNS」「入站」「TLS 分片」「代理链」「路由选项」以及路由规则卡片，统一接入极光玻璃顶部状态横幅、分组卡片容器与语义状态胶囊，彻底消除原生裸列表割裂感。

可用 SHA256SUMS.txt 核验安装包的完整性。
