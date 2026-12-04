**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.1/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.1/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- Android 和 Windows 连接期间，内置 IPPure 检测要求使用 VPN 模式并开启防泄露，让 WebRTC 通过隧道。Android 防泄露模式也会接管 RelayDeck 自身的流量。外部浏览器同样需要 VPN 模式和防泄露。
- 修复订阅导入时，策略组默认选中了空测速组但仍有可用代理的情况。可用的代理成员会接替空组。遇到没有可用代理或仍依赖空组的配置，会显示具体原因。刷新失败时保留原配置。

- 选择地区后保留当前可用节点。只有连续两轮测不通，或连续两轮延迟至少 800 ms 且有明显更快的同地区节点，才自动切换。
- Android 服务通知、快捷设置磁贴与 Windows 通知区域换用新的盾牌标志。Android 通知详情使用 RelayDeck 的彩色应用图标。
- 服务状态为 13 项服务添加对应图标，旁边继续显示可达性和响应时间。

可用 SHA256SUMS.txt 验证四个安装包的完整性。
