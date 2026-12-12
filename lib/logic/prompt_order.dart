import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/sampler_preset.dart';
import 'group_chat.dart';
import 'macros.dart';
import 'prompt_post_process.dart';
import 'prompt_turns.dart';
import 'world_info_engine.dart';

const _generationNormal = 'normal';
const _generationContinue = 'continue';
const _exampleUser = 'example_user';
const _exampleAssistant = 'example_assistant';

/// 按预设的 `prompt_order` 组装请求，再做酒馆的后处理。
///
/// 没有顺序表的预设仍走 [PromptBuilder] 里原来的固定顺序。
OrderedAssembly assemblePresetPrompt({
  required SamplerPreset preset,
  required CharacterCard character,
  required LoreScanResult lore,
  required List<ChatMessage> history,
  required String charName,
  required String userName,
  required String persona,
  required bool continueReply,
  GroupPrompt? group,
}) {
  String sub(String input, {String original = ''}) {
    return substituteParams(
      input,
      charName: charName,
      userName: userName,
      original: original,
      scenario: character.scenario,
      personality: character.personality,
      inGroup: group != null,
      group: group?.group ?? '',
      groupNotMuted: group?.groupNotMuted ?? '',
      notChar: group == null ? '' : notCharNames(userName: userName, charName: charName, memberNames: group.memberNames),
    );
  }

  final prompts = {for (final prompt in preset.prompts) prompt.identifier: prompt};
  final generation = continueReply ? _generationContinue : _generationNormal;
  final absolute = <PresetPrompt>[
    for (final entry in preset.promptOrder)
      if (prompts[entry.identifier] case final prompt?)
        if (prompt.isAbsolute && entry.enabled && prompt.triggersOn(generation)) prompt,
  ];
  final messages = <PreparedMessage>[];
  final withheld = <PromptTurn>[];

  for (final entry in preset.promptOrder) {
    final prompt = prompts[entry.identifier];
    if (prompt == null || prompt.isAbsolute) continue;
    final enabled = entry.enabled && prompt.triggersOn(generation);
    if (!enabled && entry.identifier != 'main') continue;
    if (entry.identifier == 'groupNudge') continue;
    if (entry.identifier == 'chatHistory') {
      if (enabled) {
        messages.addAll(_chatHistory(
          preset,
          history,
          character,
          lore,
          persona,
          charName: charName,
          userName: userName,
          sub: sub,
          absolute: absolute,
          withheld: withheld,
          group: group,
        ));
      }
      continue;
    }
    if (entry.identifier == 'dialogueExamples') {
      if (enabled) messages.addAll(_examples(preset, character, lore, sub));
      continue;
    }
    final filled = enabled ? _inlineContent(preset, prompt, character, lore, persona, sub) : null;
    if (filled != null && filled.withheld.trim().isNotEmpty) {
      withheld.add(PromptTurn('system', filled.withheld.trim(), label: filled.withheldLabel));
    }
    final content = filled?.content.trim() ?? '';
    if (content.isEmpty) continue;
    messages.add(PreparedMessage(prompt.role, content, label: filled!.label));
  }

  if (continueReply) {
    final nudge = sub(preset.continuePrompt).trim();
    if (nudge.isNotEmpty) messages.add(PreparedMessage('system', nudge, label: '预设 · 继续写'));
  }

  var prepared = messages;
  if (preset.mergeSystem) prepared = squashUnnamedSystems(prepared);
  prepared = postProcessPrompt(
    prepared,
    type: preset.postProcessing,
    charName: charName,
    userName: userName,
  );
  return OrderedAssembly(
    turns: [for (final message in prepared) PromptTurn(message.role, message.content, label: message.label)],
    withheld: withheld,
  );
}

class OrderedAssembly {
  const OrderedAssembly({required this.turns, required this.withheld});

  final List<PromptTurn> turns;
  final List<PromptTurn> withheld;
}

class _Filled {
  const _Filled(this.content, this.label, {this.withheld = '', this.withheldLabel = ''});

  final String content;
  final String label;
  final String withheld;
  final String withheldLabel;
}

_Filled _inlineContent(
  SamplerPreset preset,
  PresetPrompt prompt,
  CharacterCard character,
  LoreScanResult lore,
  String persona,
  String Function(String input, {String original}) sub,
) {
  switch (prompt.identifier) {
    case 'main':
      return _overridden(prompt, character.systemPrompt, sub, sentLabel: '角色卡 · 系统提示', presetLabel: '预设 · 主提示');
    case 'jailbreak':
      return _overridden(prompt, character.postHistory, sub, sentLabel: '角色卡 · 历史后指令', presetLabel: '预设 · 历史后指令');
    case 'worldInfoBefore':
      return _Filled(_formatWorldInfo(lore.before, preset.wiFormat), '世界书（前）');
    case 'worldInfoAfter':
      return _Filled(_formatWorldInfo(lore.after, preset.wiFormat), '世界书（后）');
    case 'charDescription':
      return _Filled(sub(character.description).trim(), '角色卡 · 描述');
    case 'charPersonality':
      return _Filled(_formattedField(character.personality, preset.personalityFormat, sub), '角色卡 · 性格');
    case 'scenario':
      return _Filled(_formattedField(character.scenario, preset.scenarioFormat, sub), '角色卡 · 场景');
    case 'personaDescription':
      return _Filled(sub(persona).trim(), '用户人设');
    default:
      return _Filled(sub(prompt.content).trim(), _presetLabel(prompt));
  }
}

_Filled _overridden(
  PresetPrompt prompt,
  String override,
  String Function(String input, {String original}) sub, {
  required String sentLabel,
  required String presetLabel,
}) {
  final original = sub(prompt.content).trim();
  if (override.trim().isEmpty || prompt.forbidOverrides) {
    return _Filled(original, presetLabel);
  }
  final sent = sub(override, original: original).trim();
  final kept = original.isNotEmpty && sent.contains(original);
  return _Filled(
    sent,
    kept ? '$sentLabel（含$presetLabel）' : sentLabel,
    withheld: kept ? '' : original,
    withheldLabel: '$presetLabel（未发送）',
  );
}

String _presetLabel(PresetPrompt prompt) {
  final name = prompt.name.trim();
  return '预设 · ${name.isEmpty ? prompt.identifier : name}';
}

String _formattedField(
  String value,
  String format,
  String Function(String input, {String original}) sub,
) {
  final text = value.trim();
  if (text.isEmpty) return '';
  if (format.trim().isEmpty) return sub(text);
  return sub(format).trim();
}

String _formatWorldInfo(String value, String format) {
  final text = value.trim();
  if (text.isEmpty) return '';
  if (format.trim().isEmpty) return text;
  return format.replaceAll('{0}', text).trim();
}

List<PreparedMessage> _chatHistory(
  SamplerPreset preset,
  List<ChatMessage> history,
  CharacterCard character,
  LoreScanResult lore,
  String persona, {
  required String charName,
  required String userName,
  required String Function(String input, {String original}) sub,
  required List<PresetPrompt> absolute,
  required List<PromptTurn> withheld,
  GroupPrompt? group,
}) {
  final behavior = _namesBehavior(preset);
  final chat = <PromptTurn>[
    for (final message in history)
      if (message.content.trim().isNotEmpty)
        PromptTurn(
          message.role == 'user' ? 'user' : 'assistant',
          _historyBody(message, behavior: behavior, group: group != null, userName: userName, charName: charName),
          label: '对话',
          speaker: behavior == SamplerPreset.namesCompletion
              ? messageSpeaker(message, userName: userName, fallbackCharName: charName)
              : '',
        ),
  ];
  final injections = [
    for (final item in lore.depthInjections)
      DepthInjection(depth: item.depth, role: item.role, content: item.content, label: '世界书（深度）'),
  ];
  final note = character.depthNote;
  if (note != null && sub(note.prompt).trim().isNotEmpty) {
    injections.add(DepthInjection(depth: note.depth, role: note.role, content: sub(note.prompt).trim(), label: '角色卡 · 深度提示'));
  }
  for (final prompt in absolute) {
    final filled = _inlineContent(preset, prompt, character, lore, persona, sub);
    if (filled.withheld.trim().isNotEmpty) {
      withheld.add(PromptTurn('system', filled.withheld.trim(), label: filled.withheldLabel));
    }
    if (filled.content.trim().isEmpty) continue;
    injections.add(DepthInjection(
      depth: prompt.injectionDepth,
      role: _depthRole(prompt.role),
      content: filled.content.trim(),
      label: filled.label,
    ));
  }
  final placed = injectAtDepth(chat, injections);
  final messages = <PreparedMessage>[];
  final openerSource = group == null ? preset.newChatPrompt : group.opener;
  final openerLabel = group == null ? '预设 · 新聊天开头' : '预设 · 新群聊开头';
  final opener = sub(openerSource).trim();
  if (opener.isNotEmpty) messages.add(PreparedMessage('system', opener, label: openerLabel));
  for (final turn in placed) {
    final name = behavior == SamplerPreset.namesCompletion ? _speakerName(turn, charName, userName) : null;
    messages.add(PreparedMessage(turn.role, turn.content, name: name, label: turn.label.isEmpty ? '对话' : turn.label));
  }
  if (preset.sendIfEmpty.trim().isNotEmpty && placed.isNotEmpty && placed.last.role == 'assistant') {
    messages.add(PreparedMessage('user', sub(preset.sendIfEmpty).trim(), label: '预设 · 空则发送'));
  }
  if (group != null && _groupNudgeEnabled(preset)) {
    final nudge = sub(group.nudge).trim();
    if (nudge.isNotEmpty) messages.add(PreparedMessage('system', nudge, label: '预设 · 群聊催促'));
  }
  return messages;
}

String _historyBody(
  ChatMessage message, {
  required int behavior,
  required bool group,
  required String userName,
  required String charName,
}) {
  final speaker = messageSpeaker(message, userName: userName, fallbackCharName: charName);
  final prefix = prefixSpeakerInContent(namesBehavior: behavior, group: group, isUser: message.isUser);
  return prefix ? '$speaker: ${message.content}' : message.content;
}

bool _groupNudgeEnabled(SamplerPreset preset) {
  for (final entry in preset.promptOrder) {
    if (entry.identifier == 'groupNudge') return entry.enabled;
  }
  return true;
}

int _namesBehavior(SamplerPreset preset) {
  if (preset.namesBehavior != SamplerPreset.namesDefault) return preset.namesBehavior;
  return preset.namesInChat ? SamplerPreset.namesContent : SamplerPreset.namesDefault;
}

String? _speakerName(PromptTurn turn, String charName, String userName) {
  if (turn.speaker.isNotEmpty) return turn.speaker;
  if (turn.role == 'user') return userName;
  if (turn.role == 'assistant') return charName;
  return null;
}

int _depthRole(String role) {
  switch (role) {
    case 'user':
      return 1;
    case 'assistant':
      return 2;
    default:
      return 0;
  }
}

List<PreparedMessage> _examples(
  SamplerPreset preset,
  CharacterCard character,
  LoreScanResult lore,
  String Function(String input, {String original}) sub,
) {
  final messages = <PreparedMessage>[];
  final before = sub(lore.exampleBefore).trim();
  if (before.isNotEmpty) messages.add(PreparedMessage('system', before, label: '世界书（示例前）'));
  final blocks = _exampleBlocks(sub(character.mesExample));
  final heading = sub(preset.newExampleChatPrompt).trim();
  for (final block in blocks) {
    if (heading.isNotEmpty) messages.add(PreparedMessage('system', heading, label: '预设 · 示例开头'));
    messages.addAll(_parseExample(block, charName: sub('{{char}}'), userName: sub('{{user}}')));
  }
  final after = sub(lore.exampleAfter).trim();
  if (after.isNotEmpty) messages.add(PreparedMessage('system', after, label: '世界书（示例后）'));
  return messages;
}

/// 酒馆会给缺少 `<START>` 的示例补上开头，再按块拆开。
List<String> _exampleBlocks(String examples) {
  final trimmed = examples.trim();
  if (trimmed.isEmpty || trimmed == '<START>') return const [];
  final source = trimmed.toUpperCase().startsWith('<START>') ? trimmed : '<START>\n$trimmed';
  return source.split(RegExp('<START>', caseSensitive: false)).skip(1).map((block) => block.trim()).where((block) => block.isNotEmpty).toList();
}

/// 跳过每个示例块的第一行，其余按 `名字:` 收成 example_user / example_assistant。
List<PreparedMessage> _parseExample(String block, {required String charName, required String userName}) {
  final lines = block.split('\n');
  final messages = <PreparedMessage>[];
  final buffer = <String>[];
  String? name;
  void flush() {
    if (name == null) {
      buffer.clear();
      return;
    }
    final content = buffer.join('\n').replaceFirst(RegExp('^${RegExp.escape(name == _exampleUser ? userName : charName)}:'), '').trim();
    buffer.clear();
    if (content.isEmpty) return;
    messages.add(PreparedMessage('system', content, name: name, label: '示例对话'));
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.startsWith('$userName:')) {
      flush();
      name = _exampleUser;
    } else if (line.startsWith('$charName:')) {
      flush();
      name = _exampleAssistant;
    }
    buffer.add(line);
  }
  flush();
  return messages;
}
