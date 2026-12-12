import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/models/avatar_crop.dart';
import 'package:mini_tarven/logic/card_importer.dart';
import 'package:mini_tarven/logic/preset_importer.dart';
import 'package:mini_tarven/logic/prompt_builder.dart';
import 'package:mini_tarven/logic/prompt_post_process.dart';
import 'package:mini_tarven/logic/world_info_engine.dart';
import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/models/character_card.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/models/world_book.dart';

void main() {
  const engine = WorldInfoEngine();

  WorldBook book(List<WorldEntry> entries) {
    return WorldBook(id: 'book', name: '艾达', entries: entries);
  }

  WorldEntry entry({
    required int uid,
    List<String> keys = const [],
    List<String> secondary = const [],
    String content = '正文',
    int order = 100,
    int position = WiPosition.before,
    bool constant = false,
    bool enabled = true,
    int selectiveLogic = WiLogic.andAny,
    bool selective = true,
    int depth = 4,
    bool preventRecursion = false,
    String group = '',
    bool groupOverride = false,
  }) {
    final item = WorldEntry.blank(uid: uid);
    item.keys = keys;
    item.secondaryKeys = secondary;
    item.content = content;
    item.order = order;
    item.position = position;
    item.constant = constant;
    item.enabled = enabled;
    item.selectiveLogic = selectiveLogic;
    item.selective = selective;
    item.depth = depth;
    item.preventRecursion = preventRecursion;
    item.group = group;
    item.groupOverride = groupOverride;
    return item;
  }

  test('关键词命中、扫描深度和常驻条目', () {
    final lore = book([
      entry(uid: 1, keys: ['神树'], content: '神树是女神'),
      entry(uid: 2, keys: ['天气'], content: '今天放晴'),
      entry(uid: 3, content: '文风', constant: true, position: WiPosition.atDepth, depth: 0, order: 999),
      entry(uid: 4, keys: ['隐藏'], content: '不该出现', enabled: false),
    ]);
    final result = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['神树', '甲', '天气'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(scanDepth: 2, recursive: false),
    );
    expect(result.before, isNot(contains('神树是女神')));
    expect(result.before, contains('今天放晴'));
    expect(result.depthInjections.single.content, '文风');
    expect(result.depthInjections.single.depth, 0);
    expect(result.labels.any((label) => label.contains('隐藏')), isFalse);
  });

  test('副关键词、递归和插入顺序', () {
    final lore = book([
      entry(uid: 1, keys: ['精灵'], content: '神树在西方', order: 100),
      entry(uid: 2, keys: ['神树'], content: '神树是女神', order: 50),
      entry(uid: 3, keys: ['森林'], secondary: ['雨'], content: '淋雨的森林', order: 10),
    ]);
    final result = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['我看见了精灵'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(scanDepth: 4, recursive: true, maxRecursion: 3),
    );
    expect(result.before, '神树是女神\n神树在西方');
    expect(result.before, isNot(contains('淋雨的森林')));

    final rainy = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['森林里下雨了'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: false),
    );
    expect(rainy.before, contains('淋雨的森林'));
  });

  test('阻止递归和预算只留给高顺序条目', () {
    final stopped = book([
      entry(uid: 1, keys: ['精灵'], content: '神树在西方', preventRecursion: true),
      entry(uid: 2, keys: ['神树'], content: '不该递归出来'),
    ]);
    final blocked = engine.scan(
      characterBooks: [stopped],
      globalBooks: const [],
      messages: const ['精灵'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: true, maxRecursion: 3),
    );
    expect(blocked.before, '神树在西方');

    final budgeted = book([
      entry(uid: 1, keys: ['甲'], content: '123456789012345', order: 200),
      entry(uid: 2, keys: ['甲'], content: '小', order: 10),
    ]);
    final limited = engine.scan(
      characterBooks: [budgeted],
      globalBooks: const [],
      messages: const ['甲'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: false, budgetChars: 10),
    );
    expect(limited.entries, isEmpty);
  });

  test('分组里勾了优先的条目胜出', () {
    final lore = book([
      entry(uid: 1, keys: ['甲'], content: '高', order: 200, group: '种族'),
      entry(uid: 2, keys: ['甲'], content: '优先', order: 10, group: '种族', groupOverride: true),
    ]);
    final result = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['甲'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: false),
    );
    expect(result.entries.map((item) => item.content), ['优先']);
  });

  test('正则关键词和大小写', () {
    final lore = book([
      entry(uid: 1, keys: ['/精.?/'], content: '精灵'),
      entry(uid: 2, keys: ['Apple'], content: '水果'),
    ]);
    final matched = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['精灵喜欢 apple'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: false, caseSensitive: false),
    );
    expect(matched.before, contains('精灵'));
    expect(matched.before, contains('水果'));

    final strict = lore.entries[1];
    strict.caseSensitive = true;
    final missed = engine.scan(
      characterBooks: [lore],
      globalBooks: const [],
      messages: const ['apple'],
      charName: '艾拉',
      userName: '你',
      settings: const LoreScanSettings(recursive: false),
    );
    expect(missed.before, isNot(contains('水果')));
  });

  test('导入 v2 角色卡、v1 角色卡和世界书', () {
    const importer = CardImporter();
    final v2 = importer.importCharacterMap({
      'spec': 'chara_card_v2',
      'spec_version': '2.0',
      'data': {
        'name': '艾拉',
        'description': '精灵',
        'first_mes': '你好，{{user}}',
        'system_prompt': '用{{original}}',
        'character_book': {
          'name': '森林',
          'entries': [
            {
              'keys': ['森林'],
              'content': '有一片森林',
              'enabled': true,
              'insertion_order': 20,
              'position': 'after_char',
            },
          ],
        },
      },
    });
    expect(v2.card.name, '艾拉');
    expect(v2.world!.entries.single.position, WiPosition.after);
    expect(v2.world!.entries.single.content, '有一片森林');

    final v1 = importer.importCharacterMap({
      'name': '旧卡',
      'description': '旧描述',
      'personality': '温和',
      'first_mes': '嗨',
    });
    expect(v1.card.name, '旧卡');
    expect(v1.card.personality, '温和');
    expect(v1.world, isNull);

    final world = importer.importWorldMap({
      'name': '大陆',
      'entries': {
        '0': {'uid': 0, 'key': ['河'], 'content': '大河', 'order': 10, 'disable': false},
      },
    });
    expect(world.name, '大陆');
    expect(world.entries.single.keys, ['河']);
  });

  test('从 PNG 文本块读出角色卡', () {
    final payload = base64.encode(utf8.encode(jsonEncode({
      'spec': 'chara_card_v2',
      'data': {'name': 'PNG角色', 'first_mes': '嗨'},
    })));
    final bytes = _pngText('chara', payload);
    final imported = const CardImporter().importCharacterBytes(bytes);
    expect(imported.card.name, 'PNG角色');
    expect(extractPngCharacter(bytes), contains('PNG角色'));
  });

  test('把角色卡写回 PNG 的文本块', () {
    final source = _pngText('chara', base64.encode(utf8.encode('{"name":"旧"}')));
    final written = writeCharacterCardPng(
      source,
      jsonEncode({
        'spec': 'chara_card_v2',
        'spec_version': '2.0',
        'name': '新角色',
        'data': {'name': '新角色'},
      }),
    );
    final text = extractPngCharacter(written)!;
    expect(text, contains('新角色'));
    expect(text, contains('chara_card_v3'));
    expect(text.contains('旧'), false);
  });

  test('提示词替换名字，并把深度 0 放在最新消息之后', () {
    final card = CharacterCard.create(id: 'c', name: '艾拉');
    card.description = '{{char}}住在森林';
    card.systemPrompt = '覆盖。{{original}}';
    card.postHistory = '保持文风';
    card.linkedWorldIds = ['w'];
    final settings = AppSettings(userName: '旅人', mainPrompt: '请写{{char}}');
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: card,
      worlds: [
        WorldBook(id: 'w', name: '书', entries: [
          entry(uid: 1, content: '文风锁', constant: true, position: WiPosition.atDepth, depth: 0, order: 999),
        ]),
      ],
      history: [
        ChatMessage.user('1', '你好'),
        ChatMessage.assistant('2', '欢迎'),
      ],
    );
    expect(prompt.turns.first.role, 'system');
    expect(prompt.turns.first.content, contains('覆盖。请写艾拉'));
    expect(prompt.turns.first.content, contains('艾拉住在森林'));
    expect(prompt.turns.map((turn) => turn.role).toList(), ['system', 'user', 'assistant', 'system', 'system']);
    expect(prompt.turns[3].content, '文风锁');
    expect(prompt.turns.last.content, '保持文风');
  });

  test('旧设置会补上默认用户角色和预设', () {
    final settings = AppSettings.fromJson({
      'userName': '旅人',
      'persona': '背包客',
      'temperature': 0.4,
    });
    expect(settings.defaultPersona?.name, '旅人');
    expect(settings.persona, '背包客');
    expect(settings.presets.single.temperature, 0.4);
    expect(settings.activePreset?.name, '默认');
  });

  test('导入酒馆 OpenAI 预设', () {
    final preset = importSamplerPresetText(
      jsonEncode({
        'temperature': 0.7,
        'top_p': 0.9,
        'openai_max_tokens': 512,
        'stream_openai': false,
        'show_thoughts': false,
        'squash_system_messages': true,
        'names_behavior': 2,
        'continue_nudge_prompt': '接着写',
        'prompts': [
          {'identifier': 'main', 'content': '主提示 {{char}}'},
          {'identifier': 'jailbreak', 'content': '历史后'},
        ],
      }),
      id: 'p',
      fallbackName: '角色扮演',
    );
    expect(preset.name, '角色扮演');
    expect(preset.temperature, 0.7);
    expect(preset.topP, 0.9);
    expect(preset.maxTokens, 512);
    expect(preset.stream, false);
    expect(preset.showReasoning, false);
    expect(preset.mergeSystem, true);
    expect(preset.namesInChat, true);
    expect(preset.mainPrompt, '主提示 {{char}}');
    expect(preset.postHistoryPrompt, '历史后');
    expect(preset.continuePrompt, '接着写');
  });

  test('导入酒馆预设的提示词顺序和 merge 后处理', () {
    final preset = importSamplerPresetText(
      jsonEncode({
        'custom_prompt_post_processing': 'merge',
        'names_behavior': 2,
        'new_chat_prompt': '[开始]',
        'scenario_format': '场景：{{scenario}}',
        'prompts': [
          {'identifier': 'style', 'role': 'user', 'content': '用{{user}}的口吻'},
          {'identifier': 'main', 'role': 'system', 'content': '写{{char}}'},
          {'identifier': 'chatHistory', 'marker': true},
          {'identifier': 'jailbreak', 'role': 'system', 'content': '保持简短'},
          {'identifier': 'scenario', 'marker': true},
          {'identifier': 'off', 'role': 'system', 'content': '不要出现'},
        ],
        'prompt_order': [
          {
            'character_id': 100000,
            'order': [
              {'identifier': 'main', 'enabled': true},
            ],
          },
          {
            'character_id': 100001,
            'order': [
              {'identifier': 'style', 'enabled': true},
              {'identifier': 'off', 'enabled': false},
              {'identifier': 'scenario', 'enabled': true},
              {'identifier': 'chatHistory', 'enabled': true},
              {'identifier': 'jailbreak', 'enabled': true},
            ],
          },
        ],
      }),
      id: 'p',
      fallbackName: '顺序预设',
    );
    expect(preset.postProcessing, 'merge');
    expect(preset.namesBehavior, 2);
    expect(preset.promptOrder.map((entry) => entry.identifier).toList(), ['style', 'off', 'scenario', 'chatHistory', 'jailbreak']);

    final card = CharacterCard.create(id: 'c', name: '艾拉');
    card.scenario = '森林';
    final settings = AppSettings(
      userName: '旅人',
      presets: [preset],
      activePresetId: preset.id,
    );
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: card,
      worlds: const [],
      history: [
        ChatMessage.user('1', '你好'),
        ChatMessage.assistant('2', '在的'),
      ],
    );
    expect(prompt.turns.map((turn) => turn.role).toList(), ['user', 'system', 'user', 'assistant', 'system']);
    expect(prompt.turns[0].content, '用旅人的口吻');
    expect(prompt.turns[0].label, '预设 · style');
    expect(prompt.turns[1].label, contains('角色卡 · 场景'));
    expect(prompt.turns[1].label, contains('预设 · 新聊天开头'));
    expect(prompt.turns[1].content, '场景：森林\n\n[开始]');
    expect(prompt.turns[2].content, '旅人: 你好');
    expect(prompt.turns[3].content, '艾拉: 在的');
    expect(prompt.turns[4].content, '保持简短');
    expect(prompt.turns.map((turn) => turn.content).join('\n'), isNot(contains('不要出现')));
  });

  test('merge 把相邻同角色拼成一条，角色卡系统提示换掉 main', () {
    final merged = mergeMessages(
      [
        PreparedMessage('system', '甲'),
        PreparedMessage('system', '乙'),
        PreparedMessage('user', '问'),
        PreparedMessage('system', '丙'),
      ],
      charName: '艾拉',
      userName: '旅人',
    );
    expect(merged.map((message) => '${message.role}:${message.content}').toList(), ['system:甲\n\n乙', 'user:问', 'system:丙']);

    final semi = postProcessPrompt(
      [
        PreparedMessage('system', '开头'),
        PreparedMessage('user', '问'),
        PreparedMessage('system', '后面'),
      ],
      type: 'semi',
      charName: '艾拉',
      userName: '旅人',
    );
    expect(semi.map((message) => message.role).toList(), ['system', 'user']);
    expect(semi.last.content, '问\n\n后面');

    final preset = importSamplerPresetText(
      jsonEncode({
        'custom_prompt_post_processing': 'merge',
        'prompts': [
          {'identifier': 'main', 'role': 'system', 'content': '请写{{char}}'},
          {'identifier': 'note', 'role': 'system', 'content': '文风'},
          {'identifier': 'chatHistory', 'marker': true},
        ],
        'prompt_order': [
          {
            'character_id': 100001,
            'order': [
              {'identifier': 'main', 'enabled': true},
              {'identifier': 'note', 'enabled': true},
              {'identifier': 'chatHistory', 'enabled': true},
            ],
          },
        ],
      }),
      id: 'p2',
      fallbackName: '合并',
    );
    final card = CharacterCard.create(id: 'c', name: '艾拉');
    card.systemPrompt = '覆盖。{{original}}';
    final settings = AppSettings(presets: [preset], activePresetId: preset.id, userName: '旅人');
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: card,
      worlds: const [],
      history: [ChatMessage.user('1', '你好')],
    );
    expect(prompt.turns.first.role, 'system');
    expect(prompt.turns.first.content, '覆盖。请写艾拉\n\n文风');
    expect(prompt.turns.first.label, contains('角色卡 · 系统提示'));
    expect(prompt.turns.first.label, contains('预设 · note'));
    expect(prompt.withheld, isEmpty);
    expect(prompt.turns.last.role, 'user');
    expect(prompt.turns.last.content, '你好');

    final replaced = CharacterCard.create(id: 'c2', name: '艾拉');
    replaced.systemPrompt = '只用角色卡';
    final hidden = const PromptBuilder().build(
      settings: settings,
      character: replaced,
      worlds: const [],
      history: <ChatMessage>[],
    );
    expect(hidden.turns.first.content, contains('只用角色卡'));
    expect(hidden.withheld.single.label, '预设 · 主提示（未发送）');
    expect(hidden.withheld.single.content, '请写艾拉');
  });

  test('每个角色各自记住头像区域', () {
    final card = CharacterCard.create(id: 'c');
    card.avatarCrop = const AvatarCrop(x: 0.2, y: 0.1, s: 0.25);
    final stored = CharacterCard.fromStored(card.toStored());
    expect(stored.avatarCrop?.x, 0.2);
    expect(stored.avatarCrop?.y, 0.1);
    expect(stored.avatarCrop?.s, 0.25);
    final crop = AvatarCrop.automatic(800, 1600).clampTo(800, 1600);
    expect(crop.y, 0);
    expect(crop.x + crop.s <= 1, true);
    expect(crop.y + crop.s * 800 / 1600 <= 1, true);
  });
}

Uint8List _pngText(String keyword, String text) {
  final builder = BytesBuilder();
  builder.add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  final data = <int>[...latin1.encode(keyword), 0, ...latin1.encode(text)];
  final length = ByteData(4)..setUint32(0, data.length);
  builder.add(length.buffer.asUint8List());
  builder.add(latin1.encode('tEXt'));
  builder.add(data);
  builder.add(const [0, 0, 0, 0]);
  builder.add(const [0, 0, 0, 0]);
  builder.add(latin1.encode('IEND'));
  builder.add(const [0, 0, 0, 0]);
  return builder.toBytes();
}
