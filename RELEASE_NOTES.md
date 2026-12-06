**Android 手机通常选 [arm64 APK](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.0/RelayDeck-Android-arm64.apk)。** x86_64 模拟器和设备选 x86_64，较旧的 32 位 ARM 设备选 arm7。

**Windows 10/11 x64 选 [Windows 安装包](https://github.com/CircuitWizard-SI/RelayDeck/releases/download/v0.4.0/RelayDeck-Windows-Setup-x64.exe)。** 安装包未附 Windows Authenticode 签名。

- **视觉与交互全面升级**：重构四态霓虹星环连接核心（断开 / 连接中 / 已连接翡翠绿 / 降级琥珀警示）、双极光低开销点阵背景、统一浮空玻璃弹窗与首页卡片对齐。
- **服务与出口仪表盘**：展示 IPPure 风险评分进度条、原生/广播 IP 标签与一键复制出口 IP，服务列表按 AI / 流媒体 / 常用分组展示；改用显式触发避免后台偷跑请求。
- **一键优选与地区路由增强**：支持测速中途一键取消、单节点超时不中断整轮、上传失败自动降级优选；首页地区选择器支持多选、小写节点前缀识别与后台省电巡检节流。
- **稳定性与防泄露修复**：修复非 VPN 模式下防泄露锁死直连与直连规则顺序碰撞，防泄露改用国内可达加密直连 DNS 并新增「允许局域网直连（LAN）」子开关；放宽 IPPure 非泄漏检测限制并修复 Windows WebView2 临时目录残留。

可用 SHA256SUMS.txt 核验安装包的完整性。
