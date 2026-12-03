**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.2.0/RelayDeck-Android-arm64.apk)。** 安装器提示「ABI 不匹配」时，请核对下载的文件名。`x86_64` 适用于 x86_64 模拟器和设备，`arm7` 适用于较旧的 32 位 ARM 设备。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.2.0/RelayDeck-Windows-Setup-x64.exe)。** 安装包没有 Windows Authenticode 签名。

- 首页采用紫色立体面板、连接动效和新图标。
- 选择地区后，RelayDeck 在核心提供的可手动切换策略组中测试同地区节点，并选择当次测速延迟最低的节点。没有可用候选的组保留当前选择。
- 首页「防泄露」在断开时可设置，使用 VPN 连接后生效。它开启严格路由，停用应用的直连分流规则，优先通过 VPN 出口使用加密 DNS，并拦截识别到的 STUN。网页通话和局域网访问可能受影响。
- Android 可从防泄露面板进入系统 VPN 设置，启用「始终开启 VPN」和「阻止非 VPN 连接」。Windows 的防护随 VPN 隧道运行，断线后恢复原有网络。
- 导入或刷新时，遇到空的自动测速组会显示明确信息。刷新失败会保留上一份配置。

打开首页的「添加配置文件」，填入第三方订阅地址并点击「添加」。可在「配置文件」中切换或刷新订阅。连接流程参考 Nano，使用 Hiddify Core 的 sing-box 系列核心。Nano 账号及专有协议的兼容性尚未验证。

`SHA256SUMS.txt` 提供四个安装包的校验值。
