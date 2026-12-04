**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.3/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.3/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- 首页连接按钮下方新增「分流模式」。点选「规则」「全局」或「直连」即可切换，当前模式以紫色高亮，选择会保存。
- 「规则」按应用内分流规则处理，「全局」将接管的流量交给当前代理，「直连」使用本地网络出口。全局和直连仍执行已配置的拦截规则。
- 防泄露开关打开时，直连模式不可用。

可用 SHA256SUMS.txt 核验安装包的完整性。
