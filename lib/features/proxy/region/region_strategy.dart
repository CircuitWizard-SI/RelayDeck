import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/keep_top/keep_tags_dialog.dart' show countryOf;
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';

const _regionAliases = <String, List<String>>{
  'HK': ['香港', 'hong kong', 'hongkong', 'hkg'],
  'JP': ['日本', '东京', '東京', '大阪', 'japan', 'tokyo', 'osaka', 'nrt', 'kix'],
  'SG': ['新加坡', '狮城', '獅城', 'singapore', 'sgp'],
  'TW': ['台湾', '臺灣', '台灣', '台北', '臺北', 'taiwan', 'taipei', 'tpe'],
  'US': ['美国', '美國', '洛杉矶', '洛杉磯', '西雅图', '紐約', '纽约', 'united states', 'usa', 'lax', 'sfo'],
  'KR': ['韩国', '韓國', '首尔', '首爾', 'south korea', 'korea', 'seoul', 'icn'],
  'GB': ['英国', '英國', '伦敦', '倫敦', 'united kingdom', 'london', 'uk'],
  'DE': ['德国', '德國', '法兰克福', '法蘭克福', 'germany', 'frankfurt'],
  'AU': ['澳洲', '澳大利亚', '澳大利亞', '悉尼', 'sydney', 'australia'],
  'CA': ['加拿大', '多伦多', '多倫多', '温哥华', '溫哥華', 'canada'],
  'FR': ['法国', '法國', '巴黎', 'france', 'paris'],
  'NL': ['荷兰', '荷蘭', 'amsterdam', 'netherlands'],
  'MY': ['马来西亚', '馬來西亞', 'malaysia'],
  'TH': ['泰国', '泰國', 'thailand', 'bangkok'],
  'VN': ['越南', 'vietnam'],
  'ID': ['印度尼西亚', '印度尼西亞', '印尼', 'indonesia'],
  'IN': ['印度', 'india'],
  'CN': ['中国大陆', '中國大陸', 'china mainland', 'mainland china'],
};

String? regionOfTag(String tag) {
  final flag = countryOf(tag);
  if (countryNames.containsKey(flag)) return flag;

  final lower = tag.toLowerCase();
  final tokens = tag.split(RegExp('[^A-Za-z]+'));
  for (final entry in _regionAliases.entries) {
    for (final alias in entry.value) {
      if (alias.codeUnitAt(0) > 127) {
        if (lower.contains(alias)) return entry.key;
      } else if (RegExp(
        '(^|[^a-z])${RegExp.escape(alias)}'
        r'([^a-z]|$)',
      ).hasMatch(lower)) {
        return entry.key;
      }
    }
  }
  for (final token in tokens) {
    // Short lower-case words such as “in” are too ambiguous.
    if (token.length == 2 && token == token.toUpperCase() && countryNames.containsKey(token)) return token;
  }
  return null;
}

String? regionOfOutbound(OutboundInfo item) {
  final ipRegion = item.ipinfo.countryCode.toUpperCase();
  return countryNames.containsKey(ipRegion) ? ipRegion : regionOfTag(item.tagDisplay) ?? regionOfTag(item.tag);
}

bool isRegionalNode(OutboundInfo item) =>
    !item.isGroup &&
    item.type.isNotEmpty &&
    !const {'block', 'direct', 'dns', 'reject', 'selector', 'urltest'}.contains(item.type.toLowerCase()) &&
    !item.tag.contains('§hide§');

Set<String> regionTestTargets(Iterable<OutboundGroup> groups, Set<String> regions) => {
  for (final group in groups.where((group) => group.selectable))
    for (final item in group.items)
      if (isRegionalNode(item) && regions.contains(regionOfOutbound(item))) item.tag,
};

typedef RegionSelection = ({String group, String tag, String node, int delay});

const regionHighLatencyMs = 800;
const _minimumImprovementMs = 250;

/// Require two consecutive fresh measurements for the same selected node.
class RegionFailover {
  final _previousBad = <String, String>{};
  final _currentBad = <String, String>{};

  bool get confirming => _previousBad.isNotEmpty;

  bool shouldSwitch(OutboundGroup group, OutboundInfo active, RegionSelection? candidate, Set<String> fresh) {
    if (active.resting) return candidate != null;
    if (!fresh.contains(active.tag)) return false;
    final offline = active.status == Status.FAILED || !ConnectionConst.isValidDelay(active.urlTestDelay);
    final severelySlow =
        active.urlTestDelay >= regionHighLatencyMs &&
        candidate != null &&
        active.urlTestDelay - candidate.delay >= _minimumImprovementMs;
    if (candidate == null || (!offline && !severelySlow)) return false;
    if (_previousBad[group.tag] == active.tag) return true;
    _currentBad[group.tag] = active.tag;
    return false;
  }

  void finishRound() {
    _previousBad
      ..clear()
      ..addAll(_currentBad);
    _currentBad.clear();
  }

  void reset() {
    _previousBad.clear();
    _currentBad.clear();
  }
}

/// Chooses an initial regional node, then retains healthy selections. A parent may choose a
/// child selector, but cannot force the choice of a fixed or automatic group.
/// Children are emitted first so selecting a parent never routes to a stale child.
List<RegionSelection> planRegionSelections(
  Iterable<OutboundGroup> groups,
  Set<String> regions,
  Set<String> retested, {
  RegionFailover? failover,
}) {
  final allGroups = {for (final group in groups) group.tag: group};
  OutboundInfo? selectedNode(OutboundGroup group) {
    final visited = <String>{};
    var current = group;
    while (visited.add(current.tag)) {
      final selected = current.items.where((item) => item.tag == current.selected).firstOrNull;
      if (selected == null || isRegionalNode(selected)) return selected;
      final nested = allGroups[selected.tag];
      if (nested == null) return null;
      current = nested;
    }
    return null;
  }

  final selectors = {for (final group in groups.where((group) => group.selectable)) group.tag: group};
  final choices = <String, RegionSelection>{};
  final visiting = <String>{};
  final explored = <String>{};

  RegionSelection? visit(String tag) {
    if (!selectors.containsKey(tag) || visiting.contains(tag)) return null;
    if (explored.contains(tag)) return choices[tag];
    visiting.add(tag);
    final group = selectors[tag]!;
    RegionSelection? best;
    RegionSelection? selectedChoice;
    for (final item in group.items) {
      if (item.tag.contains('§hide§')) continue;
      final nested = visit(item.tag);
      final RegionSelection? choice;
      if (nested != null) {
        choice = (group: tag, tag: item.tag, node: nested.node, delay: nested.delay);
      } else if (isRegionalNode(item) &&
          !item.resting &&
          item.status != Status.FAILED &&
          retested.contains(item.tag) &&
          regions.contains(regionOfOutbound(item)) &&
          ConnectionConst.isValidDelay(item.urlTestDelay)) {
        choice = (group: tag, tag: item.tag, node: item.tag, delay: item.urlTestDelay);
      } else {
        choice = null;
      }
      if (choice?.tag == group.selected) selectedChoice = choice;
      if (choice != null &&
          (best == null ||
              choice.delay < best.delay ||
              (choice.delay == best.delay && choice.tag.compareTo(best.tag) < 0))) {
        best = choice;
      }
    }
    final active = selectedNode(group);
    if (failover != null && active != null && regions.contains(regionOfOutbound(active))) {
      // A healthy child may be deliberately slower than another candidate. A
      // child that has already planned a failover can keep its parent in place.
      if (selectedChoice != null && selectedChoice.node != active.tag) {
        best = selectedChoice;
      } else if (best?.node == active.tag || !failover.shouldSwitch(group, active, best, retested)) {
        best = selectedChoice;
      }
    }
    visiting.remove(tag);
    explored.add(tag);
    if (best != null) choices[tag] = best;
    return best;
  }

  for (final tag in selectors.keys) {
    visit(tag);
  }
  return choices.values.toList(growable: false);
}
