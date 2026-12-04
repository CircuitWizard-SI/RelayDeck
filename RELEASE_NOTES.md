**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.2/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.2/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- 调整 Android 防泄露模式的路由。代理核心使用底层网络建立出站连接，浏览器等其他应用继续通过 VPN。防泄露模式仍启用严格路由、加密 DNS 优先和 STUN 拦截。
- Android 连接期间可在 RelayDeck 选择 IPPure 检测项目，再由系统浏览器执行，避免内置 WebView 的 WebRTC 流量绕过 VPN。
- Android 连接通知与快捷设置磁贴换用与彩色应用标志一致的折线轮廓。系统 VPN 钥匙图标由 Android 绘制。

可用 SHA256SUMS.txt 核验安装包的完整性。
