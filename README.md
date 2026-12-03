# RelayDeck

RelayDeck 是一款 Windows 和 Android 客户端。首页集中显示连接状态、当前订阅和导入入口，连接流程参考 Nano，第三方订阅管理参考 FlClash。

打开首页的「添加配置文件」，填入服务商提供的订阅地址并点击「添加」。导入后可在「配置文件」中切换或刷新订阅。支持 Clash YAML 和 Hiddify Core 可识别的其他订阅格式。Nano 账号及专有协议兼容性尚未验证。

从 [GitHub Releases](https://github.com/CircuitWizard-SI/RelayDeck/releases) 下载。

- Android 手机通常选 `RelayDeck-Android-arm64.apk`。`arm7` 适用于较旧的 32 位 ARM 设备，`x86_64` 适用于 x86_64 模拟器和设备。
- Windows 10/11 x64 选 `RelayDeck-Windows-Setup-x64.exe`。

## 项目来源

本项目基于 [Hiddify App v5.9.15](https://github.com/hiddify/hiddify-app/tree/v5.9.15)，连接功能由 [Hiddify Core v5.9.15](https://github.com/hiddify/hiddify-core/tree/v5.9.15) 的 sing-box 系列核心提供。RelayDeck 改写了首页与订阅入口，使用独立的应用标识、签名与发布流程。原始许可证见 [Hiddify App LICENSE.md](https://github.com/hiddify/hiddify-app/blob/v5.9.15/LICENSE.md)。

两端打包见 [GitHub Actions](.github/workflows/relaydeck-release.yml)。上游项目说明见 [README.upstream.md](README.upstream.md)。
