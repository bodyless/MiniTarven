import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/logic/prompt_builder.dart';
import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/models/character_card.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/plugins/option_reply/option_reply_ui.dart';
import 'package:mini_tarven/plugins/plugin_registry.dart';
import 'package:mini_tarven/theme/tavern_theme.dart';

void main() {
  test('回复个数只接受 1 到 4', () {
    expect(clampReplyCount(null), 3);
    expect(clampReplyCount('nope'), 3);
    expect(clampReplyCount(0), 1);
    expect(clampReplyCount(1), 1);
    expect(clampReplyCount('2'), 2);
    expect(clampReplyCount(4), 4);
    expect(clampReplyCount(8), 4);
    expect(const OptionReplyConfig(replyCount: 9).replyCount, 4);
  });

  test('没配过选项回复时默认开启，个数是 3，点选先放进输入框', () {
    final config = OptionReplyConfig.fromSettings(AppSettings());
    expect(config.enabled, isTrue);
    expect(config.replyCount, OptionReplyConfig.defaultCount);
    expect(config.sendImmediately, isFalse);
    expect(optionReplyEnabled(AppSettings()), isTrue);
  });

  test('选择后立即发送能随设置保存', () {
    final settings = AppSettings(plugins: {
      OptionReplyConfig.id: const OptionReplyConfig(sendImmediately: true, replyCount: 2).toJson(),
    });
    final again = AppSettings.fromJson(settings.toJson());
    final config = OptionReplyConfig.fromSettings(again);
    expect(config.sendImmediately, isTrue);
    expect(config.replyCount, 2);
    final pick = ComposerPick(text: '去看看海', sendImmediately: config.sendImmediately);
    expect(pick.sendImmediately, isTrue);
  });

  testWidgets('关掉选项回复后，个数和子开关不再显示', (tester) async {
    var raw = const OptionReplyConfig(enabled: true, sendImmediately: true).toJson();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) {
            return OptionReplyPlugin().buildSettings(
              raw: raw,
              onChanged: (value) => setState(() => raw = value),
            );
          },
        ),
      ),
    ));

    expect(find.text('回复个数'), findsOneWidget);
    expect(find.text('选择后立即发送'), findsOneWidget);

    await tester.tap(find.text('选项回复'));
    await tester.pump();

    expect(find.text('选项回复'), findsOneWidget);
    expect(find.text('回复个数'), findsNothing);
    expect(find.text('选择后立即发送'), findsNothing);
  });

  test('灵感选项的底色比主题卡片更浅', () {
    final card = tavernTheme().cardTheme.color!;
    expect(optionReplyOptionColor.computeLuminance(), greaterThan(card.computeLuminance()));
  });

  test('插件配置随设置保存，读出来再限制个数', () {
    final settings = AppSettings(plugins: {
      OptionReplyConfig.id: {'enabled': false, 'replyCount': 9},
      'other': {'enabled': true},
    });
    final again = AppSettings.fromJson(settings.toJson());
    final config = OptionReplyConfig.fromSettings(again);
    expect(config.enabled, isFalse);
    expect(config.replyCount, 4);
    expect(again.plugins['other'], {'enabled': true});
    expect(optionReplyEnabled(again), isFalse);
  });

  test('关掉选项回复后不再提供灯泡', () {
    final plugin = installedPlugins.singleWhere((item) => item.id == OptionReplyConfig.id);
    expect(plugin.summary, '以用户视角生成模拟选项对话。');
    expect(plugin.composerTooltip, '灵感回复');
    expect(plugin.composerIcon, Icons.lightbulb_outline);
    expect(plugin.showsComposerButton(AppSettings()), isTrue);
    final off = AppSettings(plugins: {
      OptionReplyConfig.id: const OptionReplyConfig(enabled: false, replyCount: 2).toJson(),
    });
    expect(plugin.showsComposerButton(off), isFalse);
    expect(OptionReplyConfig.fromSettings(off).replyCount, 2);
  });

  test('指令要求代替用户写指定条数，有草稿才附上', () {
    final withDraft = optionReplyInstruction(count: 9, userName: '旅人', charName: '艾拉', draft: '  我想去  ');
    expect(withDraft, contains('你就是用户「旅人」'));
    expect(withDraft, contains('站在旅人这一侧'));
    expect(withDraft, contains('assistant 是旅人已经说过的话'));
    expect(withDraft, contains('user 是艾拉说过的话'));
    expect(withDraft, contains('恰好 4 条'));
    expect(withDraft, contains('1. '));
    expect(withDraft, contains('我想去'));

    final plain = optionReplyInstruction(count: 0, userName: ' ', charName: ' ');
    expect(plain, contains('恰好 1 条'));
    expect(plain, contains('你就是用户「你」'));
    expect(plain, contains('站在你这一侧'));
    expect(plain, contains('不要写角色的回复'));
    expect(plain.contains('草稿'), isFalse);
  });

  test('选项回复对调用户和角色的发言，再把用户视角的指令接在最后', () {
    final card = CharacterCard.create(id: 'c', name: '艾拉');
    final settings = AppSettings(userName: '旅人');
    final history = [ChatMessage.user('1', '你好')];
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: card,
      worlds: const [],
      history: history,
    );
    const instruction = '不要再扮演艾拉';
    final turns = withOptionReplyRequest(prompt.turns, instruction);
    expect(turns.length, prompt.turns.length + 1);
    expect(turns.last.role, 'system');
    expect(turns.last.content, instruction);
    expect(prompt.turns.any((turn) => turn.role == 'user'), isTrue);
    for (var i = 0; i < prompt.turns.length; i++) {
      expect(turns[i].content, prompt.turns[i].content);
      final role = switch (prompt.turns[i].role) {
        'user' => 'assistant',
        'assistant' => 'user',
        _ => prompt.turns[i].role,
      };
      expect(turns[i].role, role);
    }
  });

  test('流式过程中不解析思维链，结束后正文为空才用它', () {
    const reasoning = '1. 先在脑子里过一遍\n2. 再写角色的台词';
    final whileStreaming = optionReplySource(text: '', reasoning: reasoning, allowReasoning: false);
    expect(whileStreaming, '');
    expect(parseOptionReplies(whileStreaming, 2), isEmpty);
    expect(
      optionReplySource(text: '1. 去看看海', reasoning: reasoning, allowReasoning: false),
      '1. 去看看海',
    );
    expect(
      parseOptionReplies(optionReplySource(text: '  ', reasoning: reasoning, allowReasoning: true), 2),
      ['先在脑子里过一遍', '再写角色的台词'],
    );
  });

  test('从编号列表取出指定个数，并去掉引号和重复', () {
    const raw = '''
以下是几条：
1. 「去看看海」
2. "去看看海"
3. 留下来做饭
4. 我先走了
''';
    expect(parseOptionReplies(raw, 3), ['去看看海', '留下来做饭', '我先走了']);
    expect(parseOptionReplies('1、早上好\n2）再睡会', 4), ['早上好', '再睡会']);
  });

  test('没有编号时接受 JSON 数组', () {
    expect(parseOptionReplies('可以试试：\n["早上好", "再睡会"]', 4), ['早上好', '再睡会']);
  });

  test('没有编号也没有 JSON 时按行收，跳过说明', () {
    expect(parseOptionReplies('以下是候选：\n早上好\n再睡会\n', 4), ['早上好', '再睡会']);
  });
}
