**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.0/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.3.0/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- 选定地区后，连接期间定期复测，为每个可切换的策略组选取该地区延迟最低的可用节点。首页和节点页显示测速和切换结果。清除地区限制即可停止自动选优。
- Windows 和 Android 的首页、节点、订阅、设置、日志、关于、导航及常用浮窗采用统一的紫色面板和控件。电源面板新增雷达扫描和脉冲，节点页能看到自动切换时的状态反馈。
- 首页新增服务状态。检测常用服务的 HTTP 可达性，并显示出口 IP 的住宅、机房或其他网络类型，以及 HTTPS 响应延迟、波动和失败次数。VPN 模式可在面板中开启本机代理后检测。
- 服务状态内可打开 IPPure 官方测试页，包括纯净度、IP 和出口泄漏、DNS、WebRTC、浏览器指纹、Claude、Cloudflare 及同网段 IP 查询。出口卡片新增 IPPure 风险分、原生或广播 IP。
- 导入或刷新订阅时，可以清理不再可用的空测速组并保留其余节点。若没有代理节点，或其他规则仍依赖该组，应用会提示配置无效并保留已有配置。
- 更换 Android VPN 通知及快捷设置磁贴图标，以及 Windows 通知区域图标。

正常复测在上一轮结束约一分钟后开始。Android 挂起或结束应用进程时，定时测速可能暂停，回到应用会触发复测。

可用 SHA256SUMS.txt 验证四个安装包的完整性。
