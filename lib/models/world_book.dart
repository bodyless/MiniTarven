import 'dart:convert';

/// SillyTavern world-info positions.
class WiPosition {
  static const before = 0;
  static const after = 1;
  static const anTop = 2;
  static const anBottom = 3;
  static const atDepth = 4;
  static const emTop = 5;
  static const emBottom = 6;
  static const outlet = 7;
}

class WiLogic {
  static const andAny = 0;
  static const notAll = 1;
  static const notAny = 2;
  static const andAll = 3;
}

List<String> stringListOf(Object? value) {
  if (value is List) {
    return value
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  if (value is String) return splitKeys(value);
  return <String>[];
}

List<String> splitKeys(String raw) {
  return raw
      .split(RegExp(r'[,，\n]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

int? _optionalInt(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

bool? _optionalBool(Object? value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value.toString().toLowerCase();
  if (text == 'true') return true;
  if (text == 'false') return false;
  return null;
}

/// One lore entry stored in SillyTavern's flat world-info shape.
class WorldEntry {
  WorldEntry(Map<String, dynamic> raw)
      : raw = Map<String, dynamic>.from(raw);

  final Map<String, dynamic> raw;

  factory WorldEntry.blank({required int uid, int displayIndex = 0}) {
    return WorldEntry({
      'uid': uid,
      'key': <String>[],
      'keysecondary': <String>[],
      'comment': '',
      'content': '',
      'constant': false,
      'selective': true,
      'selectiveLogic': WiLogic.andAny,
      'order': 100,
      'position': WiPosition.before,
      'disable': false,
      'depth': 4,
      'probability': 100,
      'useProbability': true,
      'role': 0,
      'displayIndex': displayIndex,
      'excludeRecursion': false,
      'preventRecursion': false,
      'delayUntilRecursion': 0,
      'group': '',
      'groupOverride': false,
      'groupWeight': 100,
      'ignoreBudget': false,
      'addMemo': false,
      'matchPersonaDescription': false,
      'matchCharacterDescription': false,
      'matchCharacterPersonality': false,
      'matchCharacterDepthPrompt': false,
      'matchScenario': false,
      'matchCreatorNotes': false,
    });
  }

  factory WorldEntry.fromLoose(Map raw, int index) {
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    final looksLikeBookEntry =
        map.containsKey('keys') || map.containsKey('insertion_order');
    if (map.containsKey('keywords') && map.containsKey('entry') && !map.containsKey('key')) {
      return WorldEntry(_fromAgnai(map, index));
    }
    if (looksLikeBookEntry && !map.containsKey('key')) {
      return WorldEntry(_fromCharacterBook(map, index));
    }
    final copy = Map<String, dynamic>.from(map);
    copy['uid'] = _optionalInt(copy['uid']) ?? index;
    copy['key'] = stringListOf(copy['key'] ?? copy['keys']);
    copy['keysecondary'] = stringListOf(copy['keysecondary'] ?? copy['secondary_keys']);
    copy['comment'] = (copy['comment'] ?? '').toString();
    copy['content'] = (copy['content'] ?? '').toString();
    copy['order'] = _optionalInt(copy['order']) ?? 100;
    copy['position'] = _optionalInt(copy['position']) ?? WiPosition.before;
    copy['disable'] = copy['disable'] == true;
    copy['constant'] = copy['constant'] == true;
    copy['selective'] = copy['selective'] != false;
    copy['selectiveLogic'] = _optionalInt(copy['selectiveLogic']) ?? WiLogic.andAny;
    copy['depth'] = _optionalInt(copy['depth']) ?? 4;
    copy['displayIndex'] = _optionalInt(copy['displayIndex']) ?? index;
    return WorldEntry(copy);
  }

  static Map<String, dynamic> _fromAgnai(Map<String, dynamic> entry, int index) {
    return WorldEntry.blank(uid: index, displayIndex: index).raw
      ..['key'] = stringListOf(entry['keywords'])
      ..['comment'] = (entry['name'] ?? '').toString()
      ..['content'] = (entry['entry'] ?? '').toString()
      ..['order'] = _optionalInt(entry['weight']) ?? 100
      ..['disable'] = entry['enabled'] == false;
  }

  static Map<String, dynamic> _fromCharacterBook(
    Map<String, dynamic> entry,
    int index,
  ) {
    final ext = entry['extensions'] is Map
        ? Map<String, dynamic>.from(entry['extensions'] as Map)
        : <String, dynamic>{};
    final position = _optionalInt(ext['position']) ??
        (entry['position'] == 'after_char' ? WiPosition.after : WiPosition.before);
    final delay = ext['delay_until_recursion'];
    final delayLevel = delay == true ? 1 : (_optionalInt(delay) ?? 0);
    final id = _optionalInt(entry['id']) ?? index;
    return {
      'uid': id,
      'key': stringListOf(entry['keys']),
      'keysecondary': stringListOf(entry['secondary_keys']),
      'comment': (entry['comment'] ?? '').toString(),
      'content': (entry['content'] ?? '').toString(),
      'constant': entry['constant'] == true,
      'selective': entry['selective'] != false,
      'selectiveLogic': _optionalInt(ext['selectiveLogic']) ?? WiLogic.andAny,
      'order': _optionalInt(entry['insertion_order']) ?? 100,
      'position': position,
      'disable': entry['enabled'] == false,
      'depth': _optionalInt(ext['depth']) ?? 4,
      'probability': _optionalInt(ext['probability']) ?? 100,
      'useProbability': ext['useProbability'] != false,
      'role': _optionalInt(ext['role']) ?? 0,
      'excludeRecursion': ext['exclude_recursion'] == true,
      'preventRecursion': ext['prevent_recursion'] == true,
      'delayUntilRecursion': delayLevel,
      'scanDepth': ext['scan_depth'],
      'caseSensitive': ext['case_sensitive'],
      'matchWholeWords': ext['match_whole_words'],
      'useGroupScoring': ext['use_group_scoring'],
      'group': (ext['group'] ?? '').toString(),
      'groupOverride': ext['group_override'] == true,
      'groupWeight': _optionalInt(ext['group_weight']) ?? 100,
      'matchPersonaDescription': ext['match_persona_description'] == true,
      'matchCharacterDescription': ext['match_character_description'] == true,
      'matchCharacterPersonality': ext['match_character_personality'] == true,
      'matchCharacterDepthPrompt': ext['match_character_depth_prompt'] == true,
      'matchScenario': ext['match_scenario'] == true,
      'matchCreatorNotes': ext['match_creator_notes'] == true,
      'ignoreBudget': ext['ignore_budget'] == true,
      'sticky': ext['sticky'],
      'cooldown': ext['cooldown'],
      'delay': ext['delay'],
      'displayIndex': _optionalInt(ext['display_index']) ?? index,
      'outletName': (ext['outlet_name'] ?? '').toString(),
      'triggers': ext['triggers'] ?? <dynamic>[],
      'vectorized': ext['vectorized'] == true,
      'addMemo': (entry['comment'] ?? '').toString().trim().isNotEmpty,
      'extensions': ext,
    };
  }

  int get uid => _optionalInt(raw['uid']) ?? 0;
  set uid(int value) => raw['uid'] = value;

  List<String> get keys => stringListOf(raw['key']);
  set keys(List<String> value) => raw['key'] = value;

  List<String> get secondaryKeys => stringListOf(raw['keysecondary']);
  set secondaryKeys(List<String> value) => raw['keysecondary'] = value;

  String get comment => (raw['comment'] ?? '').toString();
  set comment(String value) => raw['comment'] = value;

  String get content => (raw['content'] ?? '').toString();
  set content(String value) => raw['content'] = value;

  bool get constant => raw['constant'] == true;
  set constant(bool value) => raw['constant'] = value;

  bool get selective => raw['selective'] != false;
  set selective(bool value) => raw['selective'] = value;

  int get selectiveLogic => _optionalInt(raw['selectiveLogic']) ?? WiLogic.andAny;
  set selectiveLogic(int value) => raw['selectiveLogic'] = value;

  int get order => _optionalInt(raw['order']) ?? 100;
  set order(int value) => raw['order'] = value;

  int get position => _optionalInt(raw['position']) ?? WiPosition.before;
  set position(int value) => raw['position'] = value;

  bool get enabled => raw['disable'] != true;
  set enabled(bool value) => raw['disable'] = !value;

  int get depth => _optionalInt(raw['depth']) ?? 4;
  set depth(int value) => raw['depth'] = value;

  int get probability => _optionalInt(raw['probability']) ?? 100;
  set probability(int value) => raw['probability'] = value;

  bool get useProbability => raw['useProbability'] != false;
  set useProbability(bool value) => raw['useProbability'] = value;

  int get role => _optionalInt(raw['role']) ?? 0;
  set role(int value) => raw['role'] = value;

  int? get scanDepth => _optionalInt(raw['scanDepth']);
  set scanDepth(int? value) => raw['scanDepth'] = value;

  bool? get caseSensitive => _optionalBool(raw['caseSensitive']);
  set caseSensitive(bool? value) => raw['caseSensitive'] = value;

  bool? get matchWholeWords => _optionalBool(raw['matchWholeWords']);
  set matchWholeWords(bool? value) => raw['matchWholeWords'] = value;

  bool? get useGroupScoring => _optionalBool(raw['useGroupScoring']);
  set useGroupScoring(bool? value) => raw['useGroupScoring'] = value;

  bool get excludeRecursion => raw['excludeRecursion'] == true;
  set excludeRecursion(bool value) => raw['excludeRecursion'] = value;

  bool get preventRecursion => raw['preventRecursion'] == true;
  set preventRecursion(bool value) => raw['preventRecursion'] = value;

  int get delayUntilRecursion {
    final value = raw['delayUntilRecursion'];
    if (value == true) return 1;
    return _optionalInt(value) ?? 0;
  }

  set delayUntilRecursion(int value) => raw['delayUntilRecursion'] = value;

  bool get ignoreBudget => raw['ignoreBudget'] == true;
  set ignoreBudget(bool value) => raw['ignoreBudget'] = value;

  String get group => (raw['group'] ?? '').toString();
  set group(String value) => raw['group'] = value;

  bool get groupOverride => raw['groupOverride'] == true;
  set groupOverride(bool value) => raw['groupOverride'] = value;

  int get groupWeight => _optionalInt(raw['groupWeight']) ?? 100;
  set groupWeight(int value) => raw['groupWeight'] = value;

  int get displayIndex => _optionalInt(raw['displayIndex']) ?? uid;
  set displayIndex(int value) => raw['displayIndex'] = value;

  bool get matchPersonaDescription => raw['matchPersonaDescription'] == true;
  set matchPersonaDescription(bool value) => raw['matchPersonaDescription'] = value;

  bool get matchCharacterDescription => raw['matchCharacterDescription'] == true;
  set matchCharacterDescription(bool value) =>
      raw['matchCharacterDescription'] = value;

  bool get matchCharacterPersonality => raw['matchCharacterPersonality'] == true;
  set matchCharacterPersonality(bool value) =>
      raw['matchCharacterPersonality'] = value;

  bool get matchCharacterDepthPrompt => raw['matchCharacterDepthPrompt'] == true;
  set matchCharacterDepthPrompt(bool value) =>
      raw['matchCharacterDepthPrompt'] = value;

  bool get matchScenario => raw['matchScenario'] == true;
  set matchScenario(bool value) => raw['matchScenario'] = value;

  bool get matchCreatorNotes => raw['matchCreatorNotes'] == true;
  set matchCreatorNotes(bool value) => raw['matchCreatorNotes'] = value;

  String get title {
    if (comment.trim().isNotEmpty) return comment.trim();
    if (keys.isNotEmpty) return keys.take(4).join('、');
    final line = content.split('\n').map((s) => s.trim()).firstWhere(
          (s) => s.isNotEmpty,
          orElse: () => '未命名条目',
        );
    return line.length > 24 ? '${line.substring(0, 24)}…' : line;
  }

  Map<String, dynamic> toCharacterBookEntry() {
    final ext = raw['extensions'] is Map
        ? Map<String, dynamic>.from(raw['extensions'] as Map)
        : <String, dynamic>{};
    ext['position'] = position;
    ext['depth'] = depth;
    ext['probability'] = probability;
    ext['useProbability'] = useProbability;
    ext['selectiveLogic'] = selectiveLogic;
    ext['role'] = role;
    ext['exclude_recursion'] = excludeRecursion;
    ext['prevent_recursion'] = preventRecursion;
    ext['delay_until_recursion'] = delayUntilRecursion;
    ext['display_index'] = displayIndex;
    ext['scan_depth'] = scanDepth;
    ext['case_sensitive'] = caseSensitive;
    ext['match_whole_words'] = matchWholeWords;
    ext['use_group_scoring'] = useGroupScoring;
    ext['group'] = group;
    ext['group_override'] = groupOverride;
    ext['group_weight'] = groupWeight;
    ext['match_persona_description'] = matchPersonaDescription;
    ext['match_character_description'] = matchCharacterDescription;
    ext['match_character_personality'] = matchCharacterPersonality;
    ext['match_character_depth_prompt'] = matchCharacterDepthPrompt;
    ext['match_scenario'] = matchScenario;
    ext['match_creator_notes'] = matchCreatorNotes;
    ext['ignore_budget'] = ignoreBudget;
    return {
      'id': uid,
      'keys': keys,
      'secondary_keys': secondaryKeys,
      'comment': comment,
      'content': content,
      'constant': constant,
      'selective': selective,
      'insertion_order': order,
      'enabled': enabled,
      'position': position == WiPosition.after ? 'after_char' : 'before_char',
      'extensions': ext,
    };
  }
}

class WorldBook {
  WorldBook({
    required this.id,
    required this.name,
    required this.entries,
    this.originCharacterId,
  });

  String id;
  String name;
  String? originCharacterId;
  List<WorldEntry> entries;

  factory WorldBook.empty({required String id, String name = '未命名世界书'}) {
    return WorldBook(id: id, name: name, entries: []);
  }

  WorldBook copy() => WorldBook.fromStored(jsonDecode(jsonEncode(toStored())) as Map);

  Map<String, dynamic> toStored() => {
        'id': id,
        'name': name,
        'originCharacterId': originCharacterId,
        'entries': {
          for (final entry in entries) '${entry.uid}': entry.raw,
        },
      };

  /// JSON that SillyTavern's world import accepts.
  Map<String, dynamic> toExport() => {
        'name': name,
        'entries': {
          for (final entry in entries) '${entry.uid}': entry.raw,
        },
      };

  Map<String, dynamic> toCharacterBook() => {
        'name': name,
        'entries': [for (final entry in entries) entry.toCharacterBookEntry()],
      };

  factory WorldBook.fromStored(Map raw) {
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    return WorldBook(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '未命名世界书').toString(),
      originCharacterId: map['originCharacterId']?.toString(),
      entries: _readEntries(map['entries']),
    );
  }

  static List<WorldEntry> _readEntries(Object? raw) {
    final entries = <WorldEntry>[];
    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is Map) entries.add(WorldEntry.fromLoose(item, i));
      }
    } else if (raw is Map) {
      final keys = raw.keys.map((e) => e.toString()).toList();
      for (var i = 0; i < keys.length; i++) {
        final item = raw[keys[i]];
        if (item is Map) entries.add(WorldEntry.fromLoose(item, i));
      }
    }
    entries.sort((a, b) {
      final order = a.displayIndex.compareTo(b.displayIndex);
      if (order != 0) return order;
      return a.uid.compareTo(b.uid);
    });
    return entries;
  }
}
