import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum ServiceReachability { reachable, restricted, timeout, unavailable }

enum ExitIpType { residential, hosting, mobile, business, education, unknown }

const serviceCheckTargets = <String, String>{
  'Google': 'https://www.google.com/generate_204',
  'GitHub': 'https://github.com/',
  'YouTube': 'https://www.youtube.com/',
  'ChatGPT': 'https://chatgpt.com/',
  'Claude': 'https://claude.ai/',
  'Gemini': 'https://gemini.google.com/',
  'Netflix': 'https://www.netflix.com/',
  'Disney+': 'https://www.disneyplus.com/',
  'Prime Video': 'https://www.primevideo.com/',
  'Spotify': 'https://open.spotify.com/',
  'TikTok': 'https://www.tiktok.com/',
  'Discord': 'https://discord.com/',
  'Bilibili': 'https://www.bilibili.com/',
};

const _sampleUrl = 'https://www.cloudflare.com/cdn-cgi/trace';

typedef ServiceCheck = ({ServiceReachability status, int? ms, int? httpStatus});
typedef NetworkCheck = ({Map<String, ServiceCheck> services, ExitIp? exit, LinkQuality quality});

class ExitIp {
  const ExitIp({
    required this.ip,
    required this.type,
    this.organization,
    this.asn,
    this.country,
    this.riskScore,
    this.isBroadcast,
    this.source = 'ident.me',
  });
  final String ip;
  final ExitIpType type;
  final String? organization;
  final int? asn;
  final String? country;
  final int? riskScore;
  final bool? isBroadcast;
  final String source;

  static ExitIp? fromIpPure(Object? response) {
    if (response is! Map || response['ip'] is! String) return null;
    final ip = response['ip'] as String;
    if (InternetAddress.tryParse(ip) == null) return null;
    final type = switch (response['isResidential']) {
      true => ExitIpType.residential,
      false => ExitIpType.hosting,
      _ => ExitIpType.unknown,
    };
    final score = response['fraudScore'];
    final broadcast = response['isBroadcast'];
    return ExitIp(
      ip: ip,
      type: type,
      organization: response['asOrganization'] is String ? response['asOrganization'] as String : null,
      asn: response['asn'] is int ? response['asn'] as int : null,
      country: response['country'] is String ? response['country'] as String : null,
      riskScore: score is int && score >= 0 && score <= 100 ? score : null,
      isBroadcast: broadcast is bool ? broadcast : null,
      source: 'IPPure',
    );
  }

  static ExitIp? fromIdentMe(Object? response) {
    if (response is! Map || response['ip'] is! String) return null;
    final ip = response['ip'] as String;
    if (InternetAddress.tryParse(ip) == null) return null;
    final type = switch ((response['type'] as Object?).toString().trim().toLowerCase()) {
      'isp' || 'residential' => ExitIpType.residential,
      'hosting' || 'datacenter' => ExitIpType.hosting,
      'mobile' => ExitIpType.mobile,
      'business' => ExitIpType.business,
      'education' => ExitIpType.education,
      _ => ExitIpType.unknown,
    };
    return ExitIp(
      ip: ip,
      type: type,
      organization: response['aso'] is String ? response['aso'] as String : null,
      asn: response['asn'] is int ? response['asn'] as int : null,
      country: response['country'] is String ? response['country'] as String : null,
    );
  }
}

class LinkQuality {
  LinkQuality(Iterable<int?> samples) : samples = List.unmodifiable(samples);
  final List<int?> samples;

  int get received => samples.whereType<int>().length;

  int? get medianMs {
    final ordered = samples.whereType<int>().toList()..sort();
    if (ordered.isEmpty) return null;
    return ((ordered[ordered.length ~/ 2] + ordered[(ordered.length - 1) ~/ 2]) / 2).round();
  }

  int? get variationMs {
    final ordered = samples.whereType<int>().toList()..sort();
    return ordered.length < 2 ? null : ordered.last - ordered.first;
  }
}

const _browserUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

final _restrictedRedirectPattern = RegExp(
  '(unsupported|not[-_]?available|unavailable|blocked|restricted|geo[-_]?block|sorry)',
  caseSensitive: false,
);

class NetworkProbe {
  NetworkProbe({required int port, String password = ''})
    : _client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4)
        ..userAgent = _browserUserAgent
        ..findProxy = ((_) => 'PROXY 127.0.0.1:$port') {
    if (password.isNotEmpty) {
      final challenged = <(String, int, String?)>{};
      _client.addProxyCredentials('127.0.0.1', port, '', HttpClientBasicCredentials('hiddify', password));
      _client.authenticateProxy = (host, proxyPort, scheme, realm) async {
        if (host != '127.0.0.1' || proxyPort != port || scheme.toLowerCase() != 'basic') return false;
        final key = (host, proxyPort, realm);
        if (!challenged.add(key)) return false;
        _client.addProxyCredentials(host, port, realm ?? '', HttpClientBasicCredentials('hiddify', password));
        return true;
      };
    }
  }

  final HttpClient _client;
  bool _closed = false;
  static const _requestTimeout = Duration(seconds: 5);

  void close() {
    _closed = true;
    _client.close(force: true);
  }

  Future<NetworkCheck> run({Map<String, String> targets = serviceCheckTargets}) async {
    final services = <String, ServiceCheck>{};
    final pending = targets.entries.iterator;
    Future<void> serviceWorker() async {
      while (!_closed && pending.moveNext()) {
        final target = pending.current;
        services[target.key] = await checkService(Uri.parse(target.value));
      }
    }

    final exit = _exitIp();
    final quality = _quality();
    await Future.wait([for (var i = 0; i < 4; i++) serviceWorker()]);
    return (services: Map<String, ServiceCheck>.unmodifiable(services), exit: await exit, quality: await quality);
  }

  Future<ServiceCheck> checkService(Uri uri) async {
    final timer = Stopwatch()..start();
    try {
      final response = await _request(uri).timeout(_requestTimeout);
      final code = response.statusCode;
      final restrictedRedirect =
          code >= 300 &&
          code < 400 &&
          response.location != null &&
          _restrictedRedirectPattern.hasMatch(response.location!);
      final status = switch (code) {
        _ when restrictedRedirect => ServiceReachability.restricted,
        >= 200 && < 400 => ServiceReachability.reachable,
        401 || 403 || 429 || 451 => ServiceReachability.restricted,
        _ => ServiceReachability.unavailable,
      };
      return (status: status, ms: timer.elapsedMilliseconds, httpStatus: code);
    } on TimeoutException {
      return (status: ServiceReachability.timeout, ms: null, httpStatus: null);
    } catch (_) {
      return (status: ServiceReachability.unavailable, ms: null, httpStatus: null);
    }
  }

  Future<({int statusCode, String? location})> _request(Uri url) async {
    final request = await _client.getUrl(url);
    request.followRedirects = false;
    request.persistentConnection = false;
    request.headers.set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
    // Measure response headers. Circuit checks do not need the service page.
    final response = await request.close();
    final location = response.headers.value(HttpHeaders.locationHeader);
    final subscription = response.listen((_) {});
    await subscription.cancel();
    return (statusCode: response.statusCode, location: location);
  }

  Future<LinkQuality> _quality() async {
    final samples = <int?>[];
    for (var i = 0; i < 5 && !_closed; i++) {
      final sample = await checkService(Uri.parse(_sampleUrl));
      samples.add(sample.httpStatus == 200 ? sample.ms : null);
    }
    return LinkQuality(samples);
  }

  Future<ExitIp?> _exitIp() async {
    Future<Object?> lookup(Uri url) async {
      try {
        return await _readIpJson(url).timeout(_requestTimeout);
      } catch (_) {
        return null;
      }
    }

    final ipPure = ExitIp.fromIpPure(await lookup(Uri.https('my.ippure.com', '/v1/info')));
    if (ipPure != null || _closed) return ipPure;
    return ExitIp.fromIdentMe(await lookup(Uri.https('ident.me', '/json')));
  }

  Future<Object?> _readIpJson(Uri url) async {
    final request = await _client.getUrl(url);
    request.followRedirects = false;
    request.persistentConnection = false;
    final response = await request.close();
    if (response.statusCode != 200) {
      await response.listen((_) {}).cancel();
      return null;
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 16 * 1024) return null;
      bytes.addAll(chunk);
    }
    return jsonDecode(utf8.decode(bytes));
  }
}
