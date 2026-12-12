import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/logic/prompt_builder.dart';
import 'package:mini_tarven/logic/tag_visual.dart';
import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/models/character_card.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/models/tag_visual_rule.dart';
import 'package:mini_tarven/screens/chat_screen.dart';
import 'package:mini_tarven/services/repository.dart';
import 'package:mini_tarven/state/tavern_controller.dart';
import 'package:mini_tarven/widgets/tag_visual_section.dart';
import 'package:mini_tarven/widgets/tag_visual_text.dart';

void main() {
  const sample = '（看着她的眼睛）<talk>你怎么了？</talk>';
  const talkColor = 0xFFFF8A80;

  TagVisualRule rule(
    String name, {
    int color = talkColor,
    bool visible = true,
    String? id,
  }) {
    return TagVisualRule(
      id: id ?? name,
      name: name,
      color: color,
      visible: visible,
    );
  }

  test('可见标签去掉尖括号并上色，外面的字保持原样', () {
    expect(renderTagVisual(sample, [rule('talk')]), [
      const TagTextRun('（看着她的眼睛）'),
      const TagTextRun('你怎么了？', talkColor),
    ]);
  });

  test('不可见标签连同里面的字一起不出现', () {
    expect(renderTagVisual(sample, [rule('talk', visible: false)]), [
      const TagTextRun('（看着她的眼睛）'),
    ]);
    expect(
      renderTagVisual('<talk>只有这句</talk>', [rule('talk', visible: false)]),
      isEmpty,
    );
  });

  test('没配过的标签、未闭合标签和普通小于号保持原文', () {
    expect(renderTagVisual('看<foo>这里</foo>', [rule('talk')]), [
      const TagTextRun('看<foo>这里</foo>'),
    ]);
    expect(renderTagVisual('（看着她的眼睛）<talk>你怎么了', [rule('talk')]), [
      const TagTextRun('（看着她的眼睛）<talk>你怎么了'),
    ]);
    expect(renderTagVisual('a < b 而且 <talk/> 不是标签', [rule('talk')]), [
      const TagTextRun('a < b 而且 <talk/> 不是标签'),
    ]);
  });

  test('大小写不敏感，同名规则以第一条为准', () {
    expect(renderTagVisual('<Talk>你好</TALK>', [rule('talk')]), [
      const TagTextRun('你好', talkColor),
    ]);
    expect(
      renderTagVisual('<talk>你好</talk>', [
        rule('talk', color: talkColor, id: 'first'),
        rule('TALK', color: 0xFF00FF00, id: 'second'),
      ]),
      [const TagTextRun('你好', talkColor)],
    );
  });

  test('里层颜色盖过外层，隐藏的外层把里面整段丢掉', () {
    expect(
      renderTagVisual('<talk>看<whisper>这边</whisper>呀</talk>', [
        rule('talk', color: talkColor),
        rule('whisper', color: 0xFF8ECAE6),
      ]),
      [
        const TagTextRun('看', talkColor),
        const TagTextRun('这边', 0xFF8ECAE6),
        const TagTextRun('呀', talkColor),
      ],
    );
    expect(
      renderTagVisual('<talk>看<whisper>秘密</whisper>呀</talk>', [
        rule('talk', color: talkColor),
        rule('whisper', visible: false),
      ]),
      [const TagTextRun('看呀', talkColor)],
    );
    expect(
      renderTagVisual('前<talk>看<whisper>秘密</whisper></talk>后', [
        rule('talk', visible: false),
        rule('whisper', color: 0xFF8ECAE6),
      ]),
      [const TagTextRun('前后')],
    );
  });

  test('同名嵌套按层配对，空标签不会把两边拆开', () {
    expect(renderTagVisual('<talk>a<talk>b</talk>c</talk>', [rule('talk')]), [
      const TagTextRun('abc', talkColor),
    ]);
    expect(renderTagVisual('ab<talk></talk>c', [rule('talk')]), [
      const TagTextRun('abc'),
    ]);
  });

  test('嵌套超过上限时，多出来的标签按普通文字留下', () {
    var text = '底';
    for (var count = 0; count < maxTagVisualDepth + 1; count++) {
      text = '<talk>$text</talk>';
    }
    expect(renderTagVisual(text, [rule('talk')]), [
      const TagTextRun('<talk>底</talk>', talkColor),
    ]);
  });

  test('标签名只接受文字开头，后面可以接数字、下划线和连字符', () {
    expect(isValidTagName('talk'), isTrue);
    expect(isValidTagName('台词'), isTrue);
    expect(isValidTagName('_aside'), isTrue);
    expect(isValidTagName('inner-thought'), isTrue);
    expect(isValidTagName('talk2'), isTrue);
    expect(isValidTagName(''), isFalse);
    expect(isValidTagName('1talk'), isFalse);
    expect(isValidTagName('-talk'), isFalse);
    expect(isValidTagName('ta lk'), isFalse);
    expect(isValidTagName('<talk>'), isFalse);
    expect(isValidTagName('t' * (TagVisualRule.maxNameLength + 1)), isFalse);
    expect(renderTagVisual('<台词>你好</台词>', [rule('台词', color: talkColor)]), [
      const TagTextRun('你好', talkColor),
    ]);
    expect(renderTagVisual('<talk>你好</talk>', [rule('1talk')]), [
      const TagTextRun('<talk>你好</talk>'),
    ]);
  });

  test('设置会保存标签规则，旧存档没有这个字段时是空的', () {
    final settings = AppSettings(
      tagVisualRules: [rule('talk', visible: false)],
    );
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.tagVisualRules.single.name, 'talk');
    expect(restored.tagVisualRules.single.visible, isFalse);
    expect(restored.tagVisualRules.single.color, talkColor);

    final legacy = AppSettings.fromJson({'userName': '旅人'});
    expect(legacy.tagVisualRules, isEmpty);

    final filled = AppSettings.fromJson({
      'tagVisualRules': [
        {'name': 'whisper', 'color': 0x8ECAE6},
        {'name': ''},
      ],
    });
    expect(filled.tagVisualRules.single.name, 'whisper');
    expect(filled.tagVisualRules.single.color, 0xFF8ECAE6);
    expect(filled.tagVisualRules.single.id, 'tag-whisper-${0xFF8ECAE6}');
  });

  test('朗读跳过标签名，隐藏的内容不读', () {
    expect(spokenTagText(sample, [rule('talk')]), '（看着她的眼睛）你怎么了？');
    expect(spokenTagText(sample, [rule('talk', visible: false)]), '（看着她的眼睛）');
    expect(spokenTagText('<talk>你怎么了？</talk>', const []), '你怎么了？');
    expect(spokenTagText('<talk></talk>', const []), isEmpty);
    expect(spokenTagText('a < b', const []), 'a < b');
  });

  test('提示词仍提交带标签的原文', () {
    final settings = AppSettings(
      tagVisualRules: [rule('talk', visible: false)],
    );
    final prompt = const PromptBuilder().build(
      settings: settings,
      character: CharacterCard.create(id: 'c', name: '艾拉'),
      worlds: const [],
      history: [ChatMessage.assistant('1', sample)],
    );
    expect(
      prompt.turns.map((turn) => turn.content).join('\n'),
      contains(sample),
    );
  });

  testWidgets('气泡文本按规则上色，隐藏时不画出标签里的字', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TagVisualText(
          text: sample,
          rules: [TagVisualRule(id: 'talk', name: 'talk', color: talkColor)],
        ),
      ),
    );
    final shown = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(shown.toPlainText(), '（看着她的眼睛）你怎么了？');
    final children = shown.children!;
    expect((children.first as TextSpan).style?.color, isNull);
    expect((children.last as TextSpan).style?.color, const Color(talkColor));

    await tester.pumpWidget(
      MaterialApp(
        home: TagVisualText(
          text: sample,
          rules: [
            TagVisualRule(
              id: 'talk',
              name: 'talk',
              color: talkColor,
              visible: false,
            ),
          ],
        ),
      ),
    );
    expect(
      tester.widget<Text>(find.byType(Text)).textSpan!.toPlainText(),
      '（看着她的眼睛）',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TagVisualText(
          text: '<talk>只有这句</talk>',
          rules: [
            TagVisualRule(
              id: 'talk',
              name: 'talk',
              color: talkColor,
              visible: false,
            ),
          ],
        ),
      ),
    );
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('显示页可以新增规则，并在窄屏上打开调色盘', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    List<TagVisualRule> saved = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TagVisualSection(
            rules: saved,
            newId: () => 'id-1',
            onChanged: (next) => saved = next,
          ),
        ),
      ),
    );

    await tester.tap(find.text('新增规则'));
    await tester.pumpAndSettle();
    expect(find.text('预览'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'talk');
    await tester.pumpAndSettle();
    expect(find.text('（看着她的眼睛）你怎么了？'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate((widget) {
        final decoration = widget is Container ? widget.decoration : null;
        return decoration is BoxDecoration &&
            decoration.shape == BoxShape.circle &&
            decoration.color == const Color(talkColor);
      }),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(saved, hasLength(1));
    expect(saved.single.id, 'id-1');
    expect(saved.single.name, 'talk');
    expect(saved.single.visible, isTrue);
    expect(saved.single.color, talkColor);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TagVisualSection(
            rules: saved,
            newId: () => 'id-2',
            onChanged: (next) => saved = next,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(saved.single.visible, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TagVisualSection(
            rules: saved,
            newId: () => 'id-3',
            onChanged: (next) => saved = next,
          ),
        ),
      ),
    );
    await tester.tap(find.text('<talk>'));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('气泡里不会出现这段字'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有 TavernScope 时聊天页仍能按规则画出气泡', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    controller.settings.tagVisualRules = [rule('talk')];
    final now = DateTime.utc(2026, 1, 1);
    final chat = ChatSession(
      id: 'chat',
      characterId: 'missing',
      title: '试聊',
      userName: '你',
      messages: [ChatMessage.assistant('m', sample)],
      createdAt: now,
      updatedAt: now,
    );
    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: chat)));
    await tester.pump();
    expect(find.text('试聊'), findsNWidgets(2));
    expect(find.text('（看着她的眼睛）你怎么了？'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
