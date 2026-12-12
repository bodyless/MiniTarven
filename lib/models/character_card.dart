import 'dart:convert';

import 'avatar_crop.dart';

class DepthNote {
  const DepthNote({required this.prompt, required this.depth, required this.role});

  final String prompt;
  final int depth;
  final int role;
}

/// A character card kept in chara_card_v2 shape so it can be exported back
/// to SillyTavern.
class CharacterCard {
  CharacterCard({
    required this.id,
    required List<String> linkedWorldIds,
    this.embeddedWorldId,
    this.avatarCrop,
    required Map<String, dynamic> card,
  })  : linkedWorldIds = List<String>.of(linkedWorldIds),
        card = _ensureCard(card);

  String id;
  List<String> linkedWorldIds;
  String? embeddedWorldId;
  AvatarCrop? avatarCrop;
  final Map<String, dynamic> card;

  factory CharacterCard.create({
    required String id,
    String name = '未命名角色',
  }) {
    return CharacterCard(
      id: id,
      linkedWorldIds: [],
      card: {
        'spec': 'chara_card_v2',
        'spec_version': '2.0',
        'name': name,
        'description': '',
        'personality': '',
        'scenario': '',
        'first_mes': '',
        'mes_example': '',
        'data': {
          'name': name,
          'description': '',
          'personality': '',
          'scenario': '',
          'first_mes': '',
          'mes_example': '',
          'creator_notes': '',
          'system_prompt': '',
          'post_history_instructions': '',
          'alternate_greetings': <String>[],
          'tags': <String>[],
          'creator': '',
          'character_version': '',
          'extensions': <String, dynamic>{},
        },
      },
    );
  }

  static Map<String, dynamic> _ensureCard(Map<String, dynamic> raw) {
    final card = Map<String, dynamic>.from(raw);
    final dataRaw = card['data'];
    final data = dataRaw is Map
        ? dataRaw.map((key, value) => MapEntry(key.toString(), value))
        : <String, dynamic>{};
    card['data'] = data;
    card['spec'] ??= 'chara_card_v2';
    card['spec_version'] ??= '2.0';
    for (final key in ['name', 'description', 'personality', 'scenario', 'first_mes', 'mes_example']) {
      data[key] ??= card[key] ?? '';
      card[key] ??= data[key];
    }
    data['alternate_greetings'] ??= <String>[];
    data['tags'] ??= <String>[];
    data['creator_notes'] ??= card['creatorcomment'] ?? '';
    data['system_prompt'] ??= '';
    data['post_history_instructions'] ??= '';
    data['creator'] ??= '';
    data['character_version'] ??= '';
    data['extensions'] ??= <String, dynamic>{};
    return card;
  }

  Map<String, dynamic> get data => card['data'] as Map<String, dynamic>;

  String _text(String key) => (data[key] ?? '').toString();

  void _setMirrored(String key, String value) {
    data[key] = value;
    card[key] = value;
  }

  String get name => _text('name');
  set name(String value) => _setMirrored('name', value);

  String get description => _text('description');
  set description(String value) => _setMirrored('description', value);

  String get personality => _text('personality');
  set personality(String value) => _setMirrored('personality', value);

  String get scenario => _text('scenario');
  set scenario(String value) => _setMirrored('scenario', value);

  String get firstMes => _text('first_mes');
  set firstMes(String value) => _setMirrored('first_mes', value);

  String get mesExample => _text('mes_example');
  set mesExample(String value) => _setMirrored('mes_example', value);

  String get creatorNotes => _text('creator_notes');
  set creatorNotes(String value) => data['creator_notes'] = value;

  String get systemPrompt => _text('system_prompt');
  set systemPrompt(String value) => data['system_prompt'] = value;

  String get postHistory => _text('post_history_instructions');
  set postHistory(String value) => data['post_history_instructions'] = value;

  String get creator => _text('creator');
  set creator(String value) => data['creator'] = value;

  String get characterVersion => _text('character_version');
  set characterVersion(String value) => data['character_version'] = value;

  List<String> get alternateGreetings {
    final value = data['alternate_greetings'];
    if (value is! List) return <String>[];
    return value.map((e) => e.toString()).toList();
  }

  set alternateGreetings(List<String> value) {
    data['alternate_greetings'] = value;
  }

  List<String> get tags {
    final value = data['tags'];
    if (value is! List) return <String>[];
    return value.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();
  }

  set tags(List<String> value) => data['tags'] = value;

  List<String> get greetings {
    return [firstMes, ...alternateGreetings].where((s) => s.trim().isNotEmpty).toList();
  }

  /// 群聊自然顺序用的健谈程度。卡里没有就用酒馆的默认 0.5。
  static const defaultTalkativeness = 0.5;

  double get talkativeness {
    final ext = data['extensions'];
    if (ext is! Map) return defaultTalkativeness;
    final value = ext['talkativeness'];
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? defaultTalkativeness;
  }

  DepthNote? get depthNote {
    final ext = data['extensions'];
    if (ext is! Map) return null;
    final note = ext['depth_prompt'];
    if (note is! Map) return null;
    final prompt = (note['prompt'] ?? '').toString();
    if (prompt.trim().isEmpty) return null;
    final depth = note['depth'] is num ? (note['depth'] as num).toInt() : 4;
    final roleRaw = note['role'];
    var role = 0;
    if (roleRaw is num) {
      role = roleRaw.toInt();
    } else if (roleRaw == 'user') {
      role = 1;
    } else if (roleRaw == 'assistant') {
      role = 2;
    }
    return DepthNote(prompt: prompt, depth: depth, role: role);
  }

  void setDepthNote({required String prompt, required int depth, required int role}) {
    final ext = data['extensions'] is Map
        ? Map<String, dynamic>.from(data['extensions'] as Map)
        : <String, dynamic>{};
    if (prompt.trim().isEmpty) {
      ext.remove('depth_prompt');
    } else {
      ext['depth_prompt'] = {'prompt': prompt, 'depth': depth, 'role': role};
    }
    data['extensions'] = ext;
  }

  CharacterCard copy() => CharacterCard.fromStored(
        jsonDecode(jsonEncode(toStored())) as Map,
      );

  Map<String, dynamic> toStored() => {
        'id': id,
        'linkedWorldIds': linkedWorldIds,
        'embeddedWorldId': embeddedWorldId,
        'avatarCrop': avatarCrop?.toJson(),
        'card': card,
      };

  factory CharacterCard.fromStored(Map raw) {
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    final cardRaw = map['card'];
    if (cardRaw is! Map) {
      throw const FormatException('角色存档缺少 card');
    }
    final links = map['linkedWorldIds'];
    return CharacterCard(
      id: (map['id'] ?? '').toString(),
      linkedWorldIds: links is List ? links.map((e) => e.toString()).toList() : [],
      embeddedWorldId: map['embeddedWorldId']?.toString(),
      avatarCrop: AvatarCrop.parse(map['avatarCrop']),
      card: cardRaw.map((key, value) => MapEntry(key.toString(), value)),
    );
  }
}
