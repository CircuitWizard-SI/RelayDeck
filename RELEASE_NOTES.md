**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.1/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.1/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- Android 在 VPN 防泄露模式下也会接管 RelayDeck 内置浏览器的流量，拦截识别到的 WebRTC STUN 请求。连接期间打开 IPPure 需要先启用 VPN 防泄露。
- Windows 内置 IPPure 浏览器通过本机代理访问网页，并关闭 WebRTC 的非代理 UDP。外部浏览器的流量防护请使用 VPN 模式并开启防泄露。
- 修复订阅导入时，策略组默认选中了空测速组但仍有可用代理的情况。可用的代理成员会接替空组。遇到没有可用代理或仍依赖空组的配置，会显示具体原因。刷新失败时保留原配置。

可用 SHA256SUMS.txt 验证四个安装包的完整性。
