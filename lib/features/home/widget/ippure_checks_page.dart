import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/data/network_check_provider.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

enum _IpPureTest {
  purity('/', '/en/', 'IP 纯净度', 'IP quality', false),
  leaks('/IP-leak-Detect.html', '/en/IP-leak-Detect.html', 'IP 泄漏', 'IP leaks', true),
  outbound('/IP-Outbound-Detect.html', '/en/IP-Outbound-Detect.html', '出口检测', 'Outbound IP', false),
  dns('/DNS-Leak-Detect.html', '/en/DNS-Leak-Detect.html', 'DNS 泄漏', 'DNS leaks', true),
  webRtc('/Browser-WebRTC-Leak-Detect.html', '/en/Browser-WebRTC-Leak-Detect.html', 'WebRTC 泄漏', 'WebRTC leaks', true),
  fingerprint('/fingerprint.html', '/en/fingerprint.html', '浏览器指纹', 'Browser fingerprint', false),
  claude('/claude.html', '/claude.html', 'Claude 检测', 'Claude check', false),
  cloudflare('/cloudflare.html', '/en/cloudflare.html', 'Cloudflare 检测', 'Cloudflare check', false),
  neighbors('/neighbors.html', '/en/neighbors.html', '同网段 IP', 'Neighbor IPs', false),
  card('/MyIP-Info-Card.html', '/en/MyIP-Info-Card.html', 'IP 信息卡', 'IP info card', false);

  const _IpPureTest(this.path, this.englishPath, this.zh, this.en, this.recommendsLeakProtection);
  final String path;
  final String englishPath;
  final String zh;
  final String en;
  final bool recommendsLeakProtection;

  Uri url(bool chinese) => Uri.https('ippure.com', chinese ? path : englishPath);
}

String _cloudflareHint(bool zh) => zh
    ? '风险指数反映当前出口和浏览器触发网站验证的可能性。对比节点时，请在同一浏览器里复测，并用「出口检测」确认 IP 已切换。'
    : 'This score estimates challenge risk for your exit and browser. Compare nodes in the same browser and confirm the IP changed in Outbound IP.';

Future<void> openIpPureChecks(BuildContext context) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const _IpPureChecksPage()));

typedef _BrowserRoute = ({bool connected, bool protectedVpn, bool proxyReady, int port, bool proxyAuth});

final _browserRouteProvider = Provider.autoDispose<_BrowserRoute>((ref) {
  final connected = ref.watch(serviceRunningProvider);
  final mode = ref.watch(ConfigOptions.serviceMode);
  return (
    connected: connected,
    protectedVpn: ref.watch(ConfigOptions.effectiveLeakProtection),
    proxyReady: ref.watch(networkProbeAvailabilityProvider) == NetworkProbeAvailability.ready,
    port: ref.watch(ConfigOptions.mixedPort),
    proxyAuth: mode != ServiceMode.systemProxy && ref.watch(ConfigOptions.localProxyAuth),
  );
});

class _IpPureChecksPage extends ConsumerStatefulWidget {
  const _IpPureChecksPage();

  @override
  ConsumerState<_IpPureChecksPage> createState() => _IpPureChecksPageState();
}

class _IpPureChecksPageState extends ConsumerState<_IpPureChecksPage> {
  late final bool _openedConnected = ref.read(serviceRunningProvider);
  var _selectedTest = _IpPureTest.purity;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final current = ref.watch(_browserRouteProvider);
    final openedConnected = _openedConnected;
    final String? message;
    if (!current.connected && openedConnected) {
      message = zh ? '线路已断开，重新连接后可继续测试。' : 'The route disconnected. Reconnect to continue testing.';
    } else if (!Platform.isAndroid && !Platform.isWindows) {
      message = zh ? '应用内测试支持 Android 和 Windows。' : 'In-app tests are available on Android and Windows.';
    } else if (current.connected && !Platform.isAndroid && !current.proxyReady) {
      message = zh ? '请先在服务检测中开启本机代理。' : 'Enable the local proxy in Service check first.';
    } else if (current.connected && !Platform.isAndroid && current.proxyAuth) {
      message = zh
          ? '应用内浏览器需要无需密码的本机代理。可在入站设置中调整后重连。'
          : 'The embedded browser needs a local proxy without authentication. Change the inbound setting and reconnect.';
    } else {
      message = null;
    }

    // Only recreate the Windows WebView2 environment when proxy routing actually changes.
    final browserKey = (connected: current.connected, port: current.connected ? current.port : 0);

    return Scaffold(
      appBar: AppBar(title: Text(zh ? 'IPPure 专项测试' : 'IPPure tests')),
      body: message != null
          ? Center(
              child: Padding(padding: const EdgeInsets.all(20), child: Text(message, textAlign: TextAlign.center)),
            )
          : Platform.isAndroid && current.connected
          ? _AndroidVpnTests(zh: zh, protectedVpn: current.protectedVpn)
          : _IpPureBrowser(
              key: ValueKey(browserKey),
              route: current,
              zh: zh,
              selectedTest: _selectedTest,
              onTestChanged: (next) => setState(() => _selectedTest = next),
            ),
    );
  }
}

// The Android client's UID is excluded so the core can reach the network.
// WebView can send WebRTC outside an HTTP proxy, so use a browser inside the VPN.
class _AndroidVpnTests extends ConsumerWidget {
  const _AndroidVpnTests({required this.zh, required this.protectedVpn});

  final bool zh;
  final bool protectedVpn;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RelayStage(
    maxWidth: 680,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        RelaySurface(
          padding: const EdgeInsets.all(14),
          accentColor: protectedVpn ? relayEmerald : relayAmber,
          child: Row(
            children: [
              RelayGlyph(
                protectedVpn ? Icons.verified_user_rounded : Icons.info_outline_rounded,
                accentColor: protectedVpn ? relayEmerald : relayAmber,
                active: protectedVpn,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  protectedVpn
                      ? (zh
                            ? '防泄露已生效，检测将在系统浏览器中打开，请保持 VPN 连接。'
                            : 'Leak protection is active. Tests open in your browser while VPN stays connected.')
                      : (zh
                            ? '当前未开启防泄露：纯净度、Claude 与 Cloudflare 检测可直接运行；若测 IP / DNS / WebRTC 泄漏，建议先开启 VPN 防泄露。'
                            : 'Leak protection is off: purity, Claude, and Cloudflare checks work normally. Turn on leak protection for strict leak tests.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final test in _IpPureTest.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: RelaySurface(
              padding: EdgeInsets.zero,
              borderRadius: 16,
              child: ListTile(
                title: Row(
                  children: [
                    Flexible(child: Text(zh ? test.zh : test.en, style: const TextStyle(fontWeight: FontWeight.w700))),
                    if (test.recommendsLeakProtection && !protectedVpn) ...[
                      const SizedBox(width: 8),
                      RelayStatusPill(label: zh ? '建议防泄露' : 'Strict VPN', color: relayAmber, compact: true),
                    ],
                  ],
                ),
                subtitle: test == _IpPureTest.cloudflare ? Text(_cloudflareHint(zh)) : null,
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () async {
                  final route = ref.read(_browserRouteProvider);
                  if (!route.connected) return;
                  var opened = false;
                  try {
                    opened = await launchUrl(test.url(zh), mode: LaunchMode.externalApplication);
                  } on Exception {
                    // Android may have no registered browser.
                  }
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(zh ? '无法打开系统浏览器。' : 'Unable to open your browser.')));
                  }
                },
              ),
            ),
          ),
      ],
    ),
  );
}

class _IpPureBrowser extends StatefulWidget {
  const _IpPureBrowser({
    super.key,
    required this.route,
    required this.zh,
    required this.selectedTest,
    required this.onTestChanged,
  });

  final _BrowserRoute route;
  final bool zh;
  final _IpPureTest selectedTest;
  final ValueChanged<_IpPureTest> onTestChanged;

  @override
  State<_IpPureBrowser> createState() => _IpPureBrowserState();
}

class _IpPureBrowserState extends State<_IpPureBrowser> {
  InAppWebViewController? _controller;
  WebViewEnvironment? _environment;
  Directory? _webData;
  var _ready = false;
  var _loading = true;
  String? _error;

  String _copy(String zh, String en) => widget.zh ? zh : en;
  WebUri get _url => WebUri.uri(widget.selectedTest.url(widget.zh));

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  static Future<void> _cleanupStaleWindowsTempDirs({String? keepPath}) async {
    try {
      await for (final entity in Directory.systemTemp.list()) {
        if (entity is! Directory) continue;
        final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
        if (!name.startsWith('relaydeck-ippure-') || entity.path == keepPath) continue;
        try {
          await entity.delete(recursive: true);
        } on FileSystemException {
          // Another active session may still hold this folder.
        }
      }
    } on FileSystemException {
      // Ignore temp directory listing errors.
    }
  }

  Future<void> _start() async {
    try {
      final route = widget.route;
      if (Platform.isWindows) {
        final version = await WebViewEnvironment.getAvailableVersion();
        if (version == null) throw UnsupportedError('WebView2 runtime unavailable');
        if (!mounted) return;
        unawaited(_cleanupStaleWindowsTempDirs());
        final data = await Directory.systemTemp.createTemp('relaydeck-ippure-');
        final args = route.connected
            ? '--proxy-server=http://127.0.0.1:${route.port} --proxy-bypass-list=<-loopback>'
            : '';
        _webData = data;
        final env = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: data.path,
            additionalBrowserArguments: args,
            allowSingleSignOnUsingOSPrimaryAccount: false,
          ),
        );
        if (!mounted) {
          await _disposeWindows(env, data);
          return;
        }
        _environment = env;
      }

      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _copy(
          '无法启动应用内浏览器。请更新系统 WebView 后重试。',
          'Unable to start the embedded browser. Update Android System WebView or WebView2 and try again.',
        );
      });
    }
  }

  static Future<void> _disposeWindows(WebViewEnvironment? env, Directory? data) async {
    await env?.dispose();
    if (data == null) return;
    // WebView2 child processes can take a moment to release file handles.
    for (final delay in const [Duration(milliseconds: 250), Duration(milliseconds: 800), Duration(milliseconds: 2000)]) {
      try {
        if (!await data.exists()) return;
        await data.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(delay);
      }
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      final env = _environment;
      final data = _webData;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_disposeWindows(env, data)));
    }
    super.dispose();
  }

  bool _isIpPure(WebUri? url) {
    if (url == null || url.scheme != 'https') return false;
    return url.host == 'ippure.com' || url.host.endsWith('.ippure.com');
  }

  @override
  Widget build(BuildContext context) {
    final showLeakBanner =
        widget.route.connected && !widget.route.protectedVpn && widget.selectedTest.recommendsLeakProtection;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<_IpPureTest>(
                    value: widget.selectedTest,
                    isExpanded: true,
                    items: [
                      for (final test in _IpPureTest.values)
                        DropdownMenuItem(value: test, child: Text(widget.zh ? test.zh : test.en)),
                    ],
                    onChanged: !_ready
                        ? null
                        : (test) {
                            if (test == null || test == widget.selectedTest) return;
                            widget.onTestChanged(test);
                            setState(() {
                              _error = null;
                              _loading = true;
                            });
                            unawaited(_controller?.loadUrl(urlRequest: URLRequest(url: WebUri.uri(test.url(widget.zh)))));
                          },
                  ),
                ),
                IconButton(
                  tooltip: _copy('重新测试', 'Run again'),
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: !_ready
                      ? null
                      : () {
                          setState(() {
                            _error = null;
                            _loading = true;
                          });
                          unawaited(_controller?.loadUrl(urlRequest: URLRequest(url: _url)));
                        },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                widget.route.connected
                    ? _copy('IPPure 官方页面 · 应用内浏览器环境', 'Official IPPure page · embedded browser')
                    : _copy('IPPure 官方页面 · 当前未连接 RelayDeck', 'Official IPPure page · RelayDeck disconnected'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          if (showLeakBanner)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: relayAmber.withValues(alpha: .14),
                  border: Border.all(color: relayAmber.withValues(alpha: .42)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, size: 16, color: relayAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _copy(
                          '当前未开启「VPN 防泄露」，此项泄漏测试可能反映直连分流或未拦截的 WebRTC。',
                          'Leak protection is off; this test may reflect direct routing or unblocked WebRTC.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.selectedTest == _IpPureTest.cloudflare)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(_cloudflareHint(widget.zh), style: Theme.of(context).textTheme.bodySmall),
            ),
          if (_loading) const RelayScan(active: true, accentColor: relayCyan),
          if (_error case final error?) Padding(padding: const EdgeInsets.all(12), child: Text(error)),
          if (_ready)
            Expanded(
              child: InAppWebView(
                webViewEnvironment: _environment,
                initialUrlRequest: URLRequest(url: _url),
                initialSettings: InAppWebViewSettings(
                  incognito: Platform.isAndroid,
                  allowFileAccess: false,
                  allowContentAccess: false,
                  geolocationEnabled: false,
                  useShouldOverrideUrlLoading: true,
                ),
                onWebViewCreated: (controller) => _controller = controller,
                shouldOverrideUrlLoading: (_, action) async => action.isForMainFrame && !_isIpPure(action.request.url)
                    ? NavigationActionPolicy.CANCEL
                    : NavigationActionPolicy.ALLOW,
                // Default action is PermissionResponseAction.DENY.
                onPermissionRequest: (_, request) async => PermissionResponse(resources: request.resources),
                onLoadStart: (_, _) {
                  if (mounted && !_loading) setState(() => _loading = true);
                },
                onLoadStop: (_, _) {
                  if (mounted && _loading) setState(() => _loading = false);
                },
                onReceivedError: (_, request, _) {
                  if (mounted && request.isForMainFrame == true) {
                    setState(() {
                      _loading = false;
                      _error = _copy('未能打开 IPPure 页面，可重新测试。', 'Could not open IPPure. Try running the test again.');
                    });
                  }
                },
              ),
            )
          else if (!_loading)
            TextButton(
              onPressed: () {
                setState(() {
                  _error = null;
                  _loading = true;
                });
                unawaited(_start());
              },
              child: Text(_copy('重试', 'Try again')),
            ),
        ],
      ),
    );
  }
}
