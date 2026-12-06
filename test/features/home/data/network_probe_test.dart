import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/home/data/network_probe.dart';

void main() {
  test('routes the service request through the local proxy and preserves a restriction response', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final probe = NetworkProbe(port: server.port);
    addTearDown(probe.close);
    addTearDown(() => server.close(force: true));
    final watched = server.first.then((request) async {
      expect(request.uri.host, 'service.invalid');
      expect(request.uri.path, '/check');
      request.response.statusCode = 403;
      await request.response.close();
    });
    final result = await probe.checkService(Uri.parse('http://service.invalid/check'));
    await watched;
    expect(result.status, ServiceReachability.restricted);
    expect(result.httpStatus, 403);
  });

  test('does not contact the destination directly when the local proxy is closed', () async {
    final destination = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final closedProxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closedProxy.port;
    await closedProxy.close();
    final probe = NetworkProbe(port: port);
    addTearDown(probe.close);
    addTearDown(() => destination.close(force: true));
    var contacts = 0;
    destination.listen((request) {
      contacts++;
      request.response.close();
    });
    final result = await probe.checkService(Uri.http('127.0.0.1:${destination.port}', '/check'));
    expect(result.status, ServiceReachability.unavailable);
    expect(contacts, 0);
  });

  test('classifies known network types and keeps absent classifications unknown', () {
    const ip = '192.0.2.8';
    expect(ExitIp.fromIdentMe({'ip': ip, 'type': 'hosting'})?.type, ExitIpType.hosting);
    expect(ExitIp.fromIdentMe({'ip': ip, 'type': 'isp'})?.type, ExitIpType.residential);
    expect(ExitIp.fromIdentMe({'ip': ip})?.type, ExitIpType.unknown);
    expect(ExitIp.fromIdentMe({'ip': 'not an IP', 'type': 'hosting'}), isNull);
  });

  test('keeps the IPPure classification and its risk and broadcast attributes', () {
    final result = ExitIp.fromIpPure({
      'ip': '2001:db8::1',
      'isResidential': false,
      'asn': 64496,
      'fraudScore': 28,
      'isBroadcast': true,
    });
    expect(result?.type, ExitIpType.hosting);
    expect(result?.riskScore, 28);
    expect(result?.isBroadcast, true);
    expect(result?.source, 'IPPure');
    expect(ExitIp.fromIpPure({'ip': '192.0.2.7'})?.type, ExitIpType.unknown);
  });

  test('keeps failed HTTPS samples separate from latency', () {
    final quality = LinkQuality([200, null, 120, 170, null]);
    expect(quality.received, 3);
    expect(quality.medianMs, 170);
    expect(quality.variationMs, 80);
  });

  test('classifies geo-blocked redirects as restricted rather than reachable', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final probe = NetworkProbe(port: server.port);
    addTearDown(probe.close);
    addTearDown(() => server.close(force: true));
    final watched = server.first.then((request) async {
      request.response.statusCode = 302;
      request.response.headers.set(HttpHeaders.locationHeader, 'https://service.invalid/unsupported-region');
      await request.response.close();
    });
    final result = await probe.checkService(Uri.parse('http://service.invalid/'));
    await watched;
    expect(result.status, ServiceReachability.restricted);
    expect(result.httpStatus, 302);
  });
}
