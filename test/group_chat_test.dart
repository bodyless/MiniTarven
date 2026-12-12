import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/logic/group_chat.dart';
import 'package:mini_tarven/logic/prompt_builder.dart';
import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/models/character_card.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/models/sampler_preset.dart';
import 'package:mini_tarven/screens/chat_list_screen.dart';
import 'package:mini_tarven/screens/chat_screen.dart';
import 'package:mini_tarven/services/repository.dart';
import 'package:mini_tarven/state/tavern_controller.dart';
import 'package:mini_tarven/state/tavern_scope.dart';

void main() {
  test('群聊字段能原样存下来', () {
    final now = DateTime.utc(2026, 1, 2);
    final chat = ChatSession(
      id: 'g',
      characterId: 'a',
      title: '群聊: 艾拉, 北辰',
      userName: '旅人',
      messages: [
        ChatMessage.user('u', '你们好'),
        ChatMessage.assistant('m', '在', speakerId: 'a', name: '艾拉'),
      ],
      createdAt: now,
      updatedAt: now,
      isGroup: true,
      memberIds: const ['a', 'b'],
      disabledMemberIds: const ['b'],
      activationStrategy: groupStrategyList,
      allowSelfResponses: true,
    );
    final restored = ChatSession.fromJson(jsonDecode(jsonEncode(chat.toJson())) as Map);
    expect(restored.isGroup, isTrue);
    expect(restored.memberIds, ['a', 'b']);
    expect(restored.disabledMemberIds, ['b']);
    expect(restored.activationStrategy, groupStrategyList);
    expect(restored.allowSelfResponses, isTrue);
    expect(restored.messages[1].speakerId, 'a');
    expect(restored.messages[1].name, '艾拉');
    expect(restored.messages[0].speakerId, isEmpty);
  });

  test('转换成群聊后，原来的角色回复记在这个角色名下', () {
    final now = DateTime.utc(2026, 1, 2);
    final chat = ChatSession(
      id: 'solo',
      characterId: 'a',
      title: '艾拉',
      userName: '旅人',
      messages: [
        ChatMessage.assistant('g', '你好'),
        ChatMessage.user('u', '在吗'),
        ChatMessage.assistant('m', '在'),
      ],
      createdAt: now,
      updatedAt: now,
    );
    applyGroupConversion(chat, speakerName: '艾拉', takenTitles: const ['群聊: 艾拉']);
    expect(chat.isGroup, isTrue);
    expect(chat.memberIds, ['a']);
    expect(chat.title, '群聊: 艾拉 2');
    expect(chat.messages[0].speakerId, 'a');
    expect(chat.messages[0].name, '艾拉');
    expect(chat.messages[1].name, isEmpty);
    expect(chat.messages[2].name, '艾拉');
  });

  test('自然顺序会点名，并拦住刚说过的人', () {
    final alice = GroupCandidate(id: 'a', name: 'Alice', talkativeness: 0);
    final bob = GroupCandidate(id: 'b', name: 'Bob', talkativeness: 0);
    final ming = GroupCandidate(id: 'm', name: '小明', talkativeness: 0);
    expect(
      activateGroupMembers(
        members: [alice, bob],
        strategy: groupStrategyNatural,
        input: 'hey Alice',
        allowSelfResponses: false,
        isUserInput: true,
        messages: const [],
        nextDouble: _highRoll,
        nextInt: _firstIndex,
      ),
      ['a'],
    );
    expect(
      activateGroupMembers(
        members: [ming],
        strategy: groupStrategyNatural,
        input: '叫小明过来',
        allowSelfResponses: false,
        isUserInput: true,
        messages: const [],
        nextDouble: _highRoll,
        nextInt: _firstIndex,
      ),
      ['m'],
    );

    final now = DateTime.utc(2026, 1, 2);
    final spoken = ChatMessage.assistant('1', '再说一句', name: 'Alice');
    spoken.createdAt = now;
    expect(
      activateGroupMembers(
        members: [alice, const GroupCandidate(id: 'b', name: 'Bob', talkativeness: 1)],
        strategy: groupStrategyNatural,
        input: '',
        allowSelfResponses: false,
        isUserInput: false,
        messages: [spoken],
        nextDouble: _lowRoll,
        nextInt: _firstIndex,
      ),
      ['b'],
    );
  });

  test('列表、手动和轮流补位按各自的规则挑人', () {
    final members = [
      const GroupCandidate(id: 'a', name: '艾拉'),
      const GroupCandidate(id: 'b', name: '北辰'),
    ];
    expect(
      activateGroupMembers(
        members: members,
        strategy: groupStrategyList,
        input: '',
        allowSelfResponses: false,
        isUserInput: true,
        messages: const [],
        nextDouble: _lowRoll,
        nextInt: _firstIndex,
      ),
      ['a', 'b'],
    );
    expect(
      activateGroupMembers(
        members: members,
        strategy: groupStrategyManual,
        input: '你好',
        allowSelfResponses: false,
        isUserInput: true,
        messages: const [],
      ),
      isEmpty,
    );
    final user = ChatMessage.user('u', '嗯');
    final spoken = ChatMessage.assistant('m', '到', speakerId: 'b', name: '北辰');
    expect(
      activateGroupMembers(
        members: members,
        strategy: groupStrategyPooled,
        input: '',
        allowSelfResponses: false,
        isUserInput: false,
        messages: [user, spoken],
        nextDouble: _lowRoll,
        nextInt: _firstIndex,
      ),
      ['a'],
    );
    expect(groupStrategyLabel(groupStrategyPooled), '轮流补位');
  });

  test('群聊提示词带上各自的名字、成员列表和催促句', () {
    final card = CharacterCard.create(id: 'a', name: '艾拉');
    final settings = AppSettings(userName: '旅人');
    final group = GroupPrompt(
      memberNames: const ['艾拉', '北辰'],
      unmutedNames: const ['艾拉'],
      nudge: SamplerPreset.defaultGroupNudgePrompt,
      opener: SamplerPreset.defaultNewGroupChatPrompt,
    );
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: card,
      worlds: const [],
      history: [
        ChatMessage.user('u', '北辰呢'),
        ChatMessage.assistant('m', '我在', speakerId: 'b', name: '北辰'),
      ],
      group: group,
    );
    final body = prompt.turns.map((turn) => turn.content).join('\n');
    expect(body, contains('北辰: 我在'));
    expect(body, isNot(contains('旅人: 北辰呢')));
    expect(body, contains('[只以艾拉的身份写下下一句回复。]'));
    expect(body, isNot(contains('{{group}}')));
    expect(prompt.turns.last.content, '[只以艾拉的身份写下下一句回复。]');

    final preset = SamplerPreset(
      id: 'p',
      name: '顺序',
      newChatPrompt: '[一对一]',
      prompts: [
        PresetPrompt(identifier: 'main', content: '写{{char}}，大家是{{charIfNotGroup}}'),
        PresetPrompt(identifier: 'chatHistory', marker: true),
        PresetPrompt(identifier: 'groupNudge', content: '{{group}}'),
      ],
      promptOrder: [
        PresetPromptToggle(identifier: 'main'),
        PresetPromptToggle(identifier: 'chatHistory'),
        PresetPromptToggle(identifier: 'groupNudge', enabled: false),
      ],
    );
    final ordered = const PromptBuilder().build(
      settings: AppSettings(userName: '旅人', presets: [preset], activePresetId: 'p'),
      character: card,
      worlds: const [],
      history: [ChatMessage.assistant('m', '到', name: '北辰')],
      group: group,
    );
    final orderedBody = ordered.turns.map((turn) => turn.content).join('\n');
    expect(ordered.turns.first.content, '写艾拉，大家是艾拉, 北辰');
    expect(orderedBody, contains('[开始一段新的群聊。群成员：艾拉, 北辰]'));
    expect(orderedBody, contains('北辰: 到'));
    expect(orderedBody, isNot(contains('只以艾拉')));
  });

  testWidgets('一对一的菜单有转换为群聊', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    final now = DateTime.utc(2026, 1, 1);
    final solo = ChatSession(
      id: 'solo',
      characterId: 'missing',
      title: '试聊',
      userName: '你',
      messages: [ChatMessage.assistant('m', '角色说了一句')],
      createdAt: now,
      updatedAt: now,
    );
    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: solo)));
    await tester.pump();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('转换为群聊'), findsOneWidget);
  });

  testWidgets('群聊按说话人显示名字，菜单里不再转换', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    final now = DateTime.utc(2026, 1, 1);
    final group = ChatSession(
      id: 'group',
      characterId: 'a',
      title: '群聊: 艾拉, 北辰',
      userName: '你',
      messages: [
        ChatMessage.assistant('1', '我先说', speakerId: 'a', name: '艾拉'),
        ChatMessage.assistant('2', '我接着', speakerId: 'b', name: '北辰'),
      ],
      createdAt: now,
      updatedAt: now,
      isGroup: true,
      memberIds: const ['a', 'b'],
    );
    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: group)));
    await tester.pump();
    expect(find.text('艾拉'), findsOneWidget);
    expect(find.text('北辰'), findsOneWidget);
    expect(find.byTooltip('群成员'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('转换为群聊'), findsNothing);
  });

  testWidgets('群聊头像在输入框上方，从左到右点谁谁说', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    controller.characters
      ..add(CharacterCard.create(id: 'a', name: '艾拉'))
      ..add(CharacterCard.create(id: 'b', name: '北辰'));
    final now = DateTime.utc(2026, 1, 1);
    final group = ChatSession(
      id: 'group',
      characterId: 'a',
      title: '群聊: 艾拉, 北辰',
      userName: '你',
      messages: const <ChatMessage>[],
      createdAt: now,
      updatedAt: now,
      isGroup: true,
      memberIds: const ['a', 'b'],
    );
    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: group)));
    await tester.pump();

    final aila = tester.getCenter(find.byTooltip('艾拉'));
    final beichen = tester.getCenter(find.byTooltip('北辰'));
    final fieldTop = tester.getTopLeft(find.byType(TextField)).dy;
    expect(aila.dx, lessThan(beichen.dx));
    expect(aila.dy, lessThan(fieldTop));
    expect(beichen.dy, lessThan(fieldTop));
    // 头像半径 18，再加头像条内边距和与输入框的空隙，底边到输入框至少空出 12。
    expect(fieldTop - aila.dy - 18, greaterThanOrEqualTo(12));

    await tester.tap(find.byTooltip('艾拉'));
    await tester.pump();
    expect(find.text('先在设置里填写接口地址和模型名'), findsOneWidget);
  });

  testWidgets('新群聊按钮在新聊天上面', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    await tester.pumpWidget(MaterialApp(
      home: TavernScope(controller: controller, child: const ChatListScreen()),
    ));
    await tester.pump();
    expect(tester.getTopLeft(find.text('新群聊')).dy, lessThan(tester.getTopLeft(find.text('新聊天')).dy));
  });
}

double _highRoll() => 1;

double _lowRoll() => 0;

int _firstIndex(int max) => 0;
