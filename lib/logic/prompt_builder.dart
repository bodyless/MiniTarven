import '../models/app_settings.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/sampler_preset.dart';
import '../models/world_book.dart';
import 'group_chat.dart';
import 'macros.dart';
import 'prompt_order.dart';
import 'prompt_turns.dart';
import 'world_info_engine.dart';

export 'prompt_turns.dart';

class PromptBuilder {
  const PromptBuilder();

  BuiltPrompt build({
    required AppSettings settings,
    required CharacterCard character,
    required List<WorldBook> worlds,
    required List<ChatMessage> history,
    bool continueReply = false,
    GroupPrompt? group,
  }) {
    final userName = settings.userName.trim().isEmpty ? '你' : settings.userName.trim();
    final charName = character.name.trim().isEmpty ? '角色' : character.name.trim();
    String sub(String input, {String original = ''}) {
      return substituteParams(
        input,
        charName: charName,
        userName: userName,
        original: original,
        inGroup: group != null,
        group: group?.group ?? '',
        groupNotMuted: group?.groupNotMuted ?? '',
        notChar: group == null
            ? ''
            : notCharNames(userName: userName, charName: charName, memberNames: group.memberNames),
      );
    }

    final linked = <WorldBook>[];
    for (final id in character.linkedWorldIds) {
      for (final world in worlds) {
        if (world.id == id) linked.add(world);
      }
    }
    final global = [
      for (final world in worlds)
        if (settings.globalWorldIds.contains(world.id)) world,
    ];

    final lore = const WorldInfoEngine().scan(
      characterBooks: linked,
      globalBooks: global,
      messages: [for (final message in history) message.content],
      charName: charName,
      userName: userName,
      context: LoreContext(
        persona: settings.persona,
        description: character.description,
        personality: character.personality,
        depthPrompt: character.depthNote?.prompt ?? '',
        scenario: character.scenario,
        creatorNotes: character.creatorNotes,
      ),
      settings: LoreScanSettings(
        scanDepth: settings.scanDepth,
        recursive: settings.recursiveScan,
        maxRecursion: settings.maxRecursion,
        budgetChars: settings.loreBudgetChars,
        strategy: settings.insertionStrategy,
        matchWholeWords: settings.matchWholeWords,
        caseSensitive: settings.caseSensitive,
        useGroupScoring: settings.useGroupScoring,
      ),
    );

    final preset = settings.activePreset;
    if (preset != null && preset.hasPromptOrder) {
      final assembled = assemblePresetPrompt(
        preset: preset,
        character: character,
        lore: lore,
        history: _trimHistory(history, settings),
        charName: charName,
        userName: userName,
        persona: settings.persona,
        continueReply: continueReply,
        group: group,
      );
      return BuiltPrompt(
        activated: lore.labels,
        turns: assembled.turns,
        withheld: assembled.withheld,
      );
    }

    final mainOriginal = sub(settings.mainPrompt.trim().isEmpty
        ? AppSettings.defaultMainPrompt
        : settings.mainPrompt);
    final main = character.systemPrompt.trim().isEmpty
        ? mainOriginal
        : sub(character.systemPrompt, original: mainOriginal);
    final jailOriginal = sub(settings.postHistoryPrompt);
    final jail = character.postHistory.trim().isEmpty
        ? jailOriginal
        : sub(character.postHistory, original: jailOriginal);

    final exampleBody = sub(character.mesExample).replaceAll(RegExp('<START>', caseSensitive: false), '{Example Dialogue:}');
    final example = [
      lore.exampleBefore,
      exampleBody.trim(),
      lore.exampleAfter,
    ].where((part) => part.trim().isNotEmpty).join('\n');

    final preamble = [
      main,
      lore.before,
      sub(settings.persona),
      sub(character.description),
      sub(character.personality),
      sub(character.scenario),
      lore.after,
      example,
    ].where((part) => part.trim().isNotEmpty).join('\n\n');

    final injections = [
      for (final item in lore.depthInjections) DepthInjection(depth: item.depth, role: item.role, content: item.content, label: '世界书（深度）'),
    ];
    final note = character.depthNote;
    if (note != null && sub(note.prompt).trim().isNotEmpty) {
      injections.add(DepthInjection(depth: note.depth, role: note.role, content: sub(note.prompt).trim(), label: '角色卡 · 深度提示'));
    }

    final namesBehavior = namesBehaviorOf(
      presetBehavior: settings.activePreset?.namesBehavior,
      namesInChat: settings.namesInChat,
    );
    final chat = <PromptTurn>[
      for (final message in _trimHistory(history, settings))
        if (message.content.trim().isNotEmpty)
          PromptTurn(
            message.role == 'user' ? 'user' : 'assistant',
            _historyBody(message, group: group, namesBehavior: namesBehavior, namesInChat: settings.namesInChat, userName: userName, charName: charName),
            label: '对话',
          ),
    ];
    final nudge = _groupNudge(group, (input) => sub(input));

    final continueText = continueReply ? sub(settings.continuePrompt).trim() : '';
    if (settings.mergeSystem) {
      final merged = [
        preamble,
        if (injections.isNotEmpty)
          injections.map((item) => item.content).where((text) => text.trim().isNotEmpty).join('\n\n'),
        if (jail.trim().isNotEmpty) jail.trim(),
        if (continueText.isNotEmpty) continueText,
      ].where((part) => part.trim().isNotEmpty).join('\n\n');
      return BuiltPrompt(
        activated: lore.labels,
        turns: [
          if (merged.trim().isNotEmpty) PromptTurn('system', merged.trim(), label: '主提示、世界书、用户人设、角色卡'),
          ...chat.map((turn) => PromptTurn(turn.role, turn.content, label: '对话')),
          if (nudge != null) nudge,
        ],
      );
    }

    final withDepth = injectAtDepth(chat, injections);
    return BuiltPrompt(
        activated: lore.labels,
        turns: [
          if (preamble.trim().isNotEmpty) PromptTurn('system', preamble.trim(), label: '主提示、世界书、用户人设、角色卡、示例对话'),
          ...withDepth.map((turn) => PromptTurn(turn.role, turn.content, label: turn.label.isEmpty ? '对话' : turn.label)),
          if (nudge != null) nudge,
          if (jail.trim().isNotEmpty) PromptTurn('system', jail.trim(), label: character.postHistory.trim().isEmpty ? '预设 · 历史后指令' : '角色卡 · 历史后指令'),
          if (continueText.isNotEmpty) PromptTurn('system', continueText, label: '预设 · 继续写'),
        ],
      );
  }

  /// 没有顺序表时，完成模式也不会走后处理，群聊仍把名字写进正文。
  String _historyBody(
    ChatMessage message, {
    required GroupPrompt? group,
    required int namesBehavior,
    required bool namesInChat,
    required String userName,
    required String charName,
  }) {
    if (group == null) {
      return namesInChat ? '${message.isUser ? userName : charName}: ${message.content}' : message.content;
    }
    final speaker = messageSpeaker(message, userName: userName, fallbackCharName: charName);
    final prefix = prefixSpeakerInContent(namesBehavior: namesBehavior, group: true, isUser: message.isUser) ||
        namesBehavior == SamplerPreset.namesCompletion;
    return prefix ? '$speaker: ${message.content}' : message.content;
  }

  PromptTurn? _groupNudge(GroupPrompt? group, String Function(String input) fill) {
    if (group == null) return null;
    final text = fill(group.nudge).trim();
    if (text.isEmpty) return null;
    return PromptTurn('system', text, label: '预设 · 群聊催促');
  }

  List<ChatMessage> _trimHistory(List<ChatMessage> history, AppSettings settings) {
    var list = history.length > settings.maxHistoryMessages && settings.maxHistoryMessages > 0
        ? history.sublist(history.length - settings.maxHistoryMessages)
        : [...history];
    if (settings.historyCharBudget <= 0) return list;
    var total = list.fold<int>(0, (sum, message) => sum + message.content.length);
    while (list.length > 2 && total > settings.historyCharBudget) {
      total -= list.first.content.length;
      list.removeAt(0);
    }
    return list;
  }
}
