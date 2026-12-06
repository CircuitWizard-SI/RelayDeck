import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/keep_top/keep_tags_dialog.dart' show countryOf;
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';

const _regionAliases = <String, List<String>>{
  'HK': ['香港', 'hong kong', 'hongkong', 'hkg', 'hkbn', 'hkt', 'pccw', 'hk'],
  'JP': ['日本', '东京', '東京', '大阪', 'japan', 'tokyo', 'osaka', 'nrt', 'kix', 'jp'],
  'SG': ['新加坡', '狮城', '獅城', 'singapore', 'sgp', 'sin', 'sg'],
  'TW': ['台湾', '臺灣', '台灣', '台北', '臺北', 'taiwan', 'taipei', 'tpe', 'hinet', 'tw'],
  'US': [
    '美国',
    '美國',
    '洛杉矶',
    '洛杉磯',
    '西雅图',
    '西雅圖',
    '纽约',
    '紐約',
    '圣何塞',
    '聖何塞',
    '硅谷',
    '矽谷',
    '芝加哥',
    '达拉斯',
    '達拉斯',
    '凤凰城',
    '鳳凰城',
    '俄勒冈',
    '弗吉尼亚',
    'united states',
    'usa',
    'los angeles',
    'san jose',
    'seattle',
    'silicon valley',
    'dallas',
    'chicago',
    'phoenix',
    'lax',
    'sfo',
    'sjc',
    'nyc',
    'sea',
    'ord',
  ],
  'KR': ['韩国', '韓國', '首尔', '首爾', '釜山', 'south korea', 'korea', 'seoul', 'icn', 'kr'],
  'GB': ['英国', '英國', '伦敦', '倫敦', 'united kingdom', 'britain', 'london', 'lhr', 'uk', 'gb'],
  'DE': ['德国', '德國', '法兰克福', '法蘭克福', 'germany', 'frankfurt', 'fra', 'de'],
  'AU': ['澳洲', '澳大利亚', '澳大利亞', '悉尼', '墨尔本', 'sydney', 'melbourne', 'australia', 'au'],
  'CA': ['加拿大', '多伦多', '多倫多', '温哥华', '溫哥華', 'canada', 'toronto', 'vancouver', 'ca'],
  'FR': ['法国', '法國', '巴黎', 'france', 'paris', 'cdg', 'fr'],
  'NL': ['荷兰', '荷蘭', '阿姆斯特丹', 'amsterdam', 'netherlands', 'ams', 'nl'],
  'RU': ['俄罗斯', '俄羅斯', '莫斯科', 'russia', 'moscow', 'ru'],
  'TR': ['土耳其', '伊斯坦布尔', 'turkey', 'turkiye', 'istanbul', 'tr'],
  'AR': ['阿根廷', 'argentina', 'buenos aires'],
  'BR': ['巴西', '圣保罗', 'brazil', 'sao paulo', 'br'],
  'CH': ['瑞士', '苏黎世', 'switzerland', 'zurich', 'ch'],
  'SE': ['瑞典', '斯德哥尔摩', 'sweden', 'stockholm'],
  'PL': ['波兰', '波蘭', '华沙', 'poland', 'warsaw', 'pl'],
  'PH': ['菲律宾', '菲律賓', '马尼拉', 'philippines', 'manila', 'ph'],
  'AE': ['阿联酋', '阿聯酋', '迪拜', '杜拜', 'dubai', 'uae', 'ae'],
  'MY': ['马来西亚', '馬來西亞', '吉隆坡', 'malaysia', 'kuala lumpur', 'kul'],
  'TH': ['泰国', '泰國', '曼谷', 'thailand', 'bangkok', 'bkk', 'th'],
  'VN': ['越南', '胡志明', '河内', 'vietnam', 'vn'],
  'ID': ['印度尼西亚', '印度尼西亞', '印尼', '雅加达', 'indonesia', 'jakarta'],
  'IN': ['印度', '孟买', '新德里', 'india', 'mumbai'],
  'CN': ['中国大陆', '中國大陸', 'china mainland', 'mainland china'],
};

// Lowercase two-letter codes that collide with common English words are only matched
// when immediately followed by digits or a separator at the start of a tag (e.g. us01, us-west).
final _prefixedAmbiguousCode = RegExp(r'^(us|in|id|my|ar|se)(?=\d|[-_\s])');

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
  final prefixed = _prefixedAmbiguousCode.firstMatch(lower.trimLeft());
  if (prefixed != null) {
    final code = prefixed.group(1)!.toUpperCase();
    if (countryNames.containsKey(code)) return code;
  }
  for (final token in tokens) {
    // Short lower-case words such as “in” are too ambiguous in free text.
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
