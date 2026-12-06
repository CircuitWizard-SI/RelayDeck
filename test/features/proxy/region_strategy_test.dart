import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/proxy/region/region_strategy.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';

OutboundInfo node(String tag, int delay, {Status status = Status.READY}) =>
    OutboundInfo(tag: tag, type: 'socks', urlTestDelay: delay, status: status);

OutboundGroup selector(String tag, List<OutboundInfo> items) => OutboundGroup(tag: tag, selectable: true, items: items);

void main() {
  test('each manual group picks the fastest fresh node and applies children first', () {
    final slow = node('JP slow', 100);
    final fast = node('JP fast', 35);
    final stale = node('JP stale', 5);
    final failed = node('JP failed', 7, status: Status.FAILED);
    final wrongRegion = node('HK fast', 9);
    final choices = planRegionSelections(
      [
        selector('Main', [slow, OutboundInfo(tag: 'Media', type: 'selector', isGroup: true)]),
        selector('Media', [fast, stale, failed, wrongRegion]),
        selector('Other', [wrongRegion]),
        OutboundGroup(tag: 'Automatic', selectable: false, items: [fast]),
      ],
      {'JP'},
      {slow.tag, fast.tag, failed.tag, wrongRegion.tag},
    );
    expect(choices.map((choice) => (choice.group, choice.tag, choice.delay)), [
      ('Media', fast.tag, 35),
      ('Main', 'Media', 35),
    ]);
  });

  test('keeps groups with no matching successful test', () {
    final failed = node('🇯🇵 Failed', 1, status: Status.FAILED);
    expect(
      planRegionSelections(
        [
          selector('Main', [failed]),
        ],
        {'JP'},
        {failed.tag},
      ),
      isEmpty,
    );
  });

  test('recognizes lowercase regional prefixes and city aliases without false positives', () {
    expect(regionOfTag('hk01-bgp'), 'HK');
    expect(regionOfTag('jp_tokyo_02'), 'JP');
    expect(regionOfTag('sg-03'), 'SG');
    expect(regionOfTag('us01-west'), 'US');
    expect(regionOfTag('圣何塞 01'), 'US');
    expect(regionOfTag('tr-istanbul'), 'TR');
    expect(regionOfTag('server in cloud'), isNull);
  });
}
