import 'dart:convert';

import '../models/sampler_preset.dart';

/// Reads a SillyTavern OpenAI preset, or a preset previously saved by this app.
SamplerPreset importSamplerPresetText(
  String text, {
  required String id,
  required String fallbackName,
}) {
  final decoded = jsonDecode(text.replaceFirst('\uFEFF', ''));
  final raw = switch (decoded) {
    Map() => decoded,
    List() when decoded.isNotEmpty && decoded.first is Map => decoded.first as Map,
    _ => throw const FormatException('预设文件必须是 JSON 对象'),
  };
  final json = raw.map((key, value) => MapEntry(key.toString(), value));
  if (json.containsKey('temperature') == false &&
      json.containsKey('temp_openai') == false &&
      json.containsKey('prompts') == false &&
      json.containsKey('mainPrompt') == false &&
      json.containsKey('topP') == false &&
      json.containsKey('top_p') == false) {
    throw const FormatException('这份 JSON 不像酒馆的对话预设');
  }
  return importSamplerPreset(json, id: id, fallbackName: fallbackName);
}

SamplerPreset importSamplerPreset(
  Map<String, dynamic> json, {
  required String id,
  required String fallbackName,
}) {
  final own = json.containsKey('mainPrompt') || json.containsKey('topP');
  if (own && json.containsKey('prompts') == false && json.containsKey('temperature') == false && json.containsKey('temp_openai') == false) {
    final preset = SamplerPreset.fromJson(json);
    preset.id = id;
    if (preset.name.trim().isEmpty) preset.name = fallbackName;
    return preset;
  }

  final preset = SamplerPreset(id: id, name: _presetName(json, fallbackName));
  final temperature = json['temperature'] ?? json['temp_openai'];
  if (temperature != null) preset.temperature = _double(temperature, preset.temperature);
  final topP = json['top_p'] ?? json['top_p_openai'] ?? json['topP'];
  if (topP != null) preset.topP = _double(topP, preset.topP);
  final maxTokens = json['openai_max_tokens'] ?? json['max_tokens'] ?? json['maxTokens'];
  if (maxTokens != null) preset.maxTokens = _int(maxTokens, preset.maxTokens);
  if (json['stream_openai'] is bool) preset.stream = json['stream_openai'] as bool;
  if (json['stream'] is bool) preset.stream = json['stream'] as bool;
  if (json['show_thoughts'] is bool) preset.showReasoning = json['show_thoughts'] as bool;
  if (json['showReasoning'] is bool) preset.showReasoning = json['showReasoning'] as bool;
  if (json.containsKey('names_behavior') || json.containsKey('names_in_completion') || json.containsKey('namesInChat') || json.containsKey('namesBehavior')) {
    preset.namesBehavior = _namesBehavior(json);
    preset.namesInChat = preset.namesBehavior >= SamplerPreset.namesCompletion || json['namesInChat'] == true || json['names_in_completion'] == true;
  }
  if (json['squash_system_messages'] is bool) preset.mergeSystem = json['squash_system_messages'] as bool;
  if (json['mergeSystem'] is bool) preset.mergeSystem = json['mergeSystem'] as bool;
  preset.postProcessing = normalizePostProcessing((json['custom_prompt_post_processing'] ?? json['postProcessing'] ?? '').toString());
  preset.wiFormat = _stringOrNull(json['wi_format']) ?? _stringOrNull(json['wiFormat']) ?? '';
  preset.scenarioFormat = _stringOrNull(json['scenario_format']) ?? _stringOrNull(json['scenarioFormat']) ?? '';
  preset.personalityFormat = _stringOrNull(json['personality_format']) ?? _stringOrNull(json['personalityFormat']) ?? '';
  preset.newChatPrompt = _stringOrNull(json['new_chat_prompt']) ?? _stringOrNull(json['newChatPrompt']) ?? '';
  if (json.containsKey('new_group_chat_prompt') || json.containsKey('newGroupChatPrompt')) {
    preset.newGroupChatPrompt = (json['new_group_chat_prompt'] ?? json['newGroupChatPrompt'] ?? '').toString();
  }
  if (json.containsKey('group_nudge_prompt') || json.containsKey('groupNudgePrompt')) {
    preset.groupNudgePrompt = (json['group_nudge_prompt'] ?? json['groupNudgePrompt'] ?? '').toString();
  } else {
    final nudge = _promptContent(json, 'groupNudge');
    if (nudge != null) preset.groupNudgePrompt = nudge;
  }
  preset.newExampleChatPrompt = _stringOrNull(json['new_example_chat_prompt']) ?? _stringOrNull(json['newExampleChatPrompt']) ?? '';
  preset.sendIfEmpty = _stringOrNull(json['send_if_empty']) ?? _stringOrNull(json['sendIfEmpty']) ?? '';
  preset.prompts = _importPrompts(json['prompts']);
  preset.promptOrder = _importPromptOrder(json['prompt_order'] ?? json['promptOrder']);
  final main = _promptContent(json, 'main') ?? _stringOrNull(json['mainPrompt']);
  if (main != null) {
    preset.mainPrompt = main.trim().isEmpty ? SamplerPreset.defaultMainPrompt : main;
  }
  final post = _promptContent(json, 'jailbreak') ?? _stringOrNull(json['postHistoryPrompt']);
  if (post != null) preset.postHistoryPrompt = post;
  final nudge = _stringOrNull(json['continue_nudge_prompt']) ?? _stringOrNull(json['continuePrompt']);
  if (nudge != null && nudge.trim().isNotEmpty) preset.continuePrompt = nudge;
  return preset;
}

String _presetName(Map<String, dynamic> json, String fallbackName) {
  final name = json['name'];
  if (name is String && name.trim().isNotEmpty && json.containsKey('prompts') == false) {
    return name.trim();
  }
  final trimmed = fallbackName.trim();
  return trimmed.isEmpty ? '导入的预设' : trimmed;
}

int _namesBehavior(Map<String, dynamic> json) {
  if (json['namesBehavior'] is num) return (json['namesBehavior'] as num).toInt();
  final behavior = json['names_behavior'];
  if (behavior is num) return behavior.toInt();
  if (json['namesInChat'] == true || json['names_in_completion'] == true) return SamplerPreset.namesContent;
  return SamplerPreset.namesDefault;
}

List<PresetPrompt> _importPrompts(Object? value) {
  if (value is! List) return <PresetPrompt>[];
  return [
    for (final item in value)
      if (item is Map) PresetPrompt.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry))),
  ];
}

/// 酒馆的顺序表按角色分桶。全局桶是 100001，旧版是 100000。没有分桶时直接当顺序列表。
List<PresetPromptToggle> _importPromptOrder(Object? value) {
  if (value is! List || value.isEmpty) return <PresetPromptToggle>[];
  final first = value.first;
  if (first is Map && first.containsKey('identifier')) {
    return _toggles(value);
  }
  Map? preferred;
  Map? fallback;
  for (final item in value) {
    if (item is! Map) continue;
    fallback ??= item;
    final id = item['character_id'];
    if (id == 100001 || id == '100001') preferred = item;
  }
  final order = (preferred ?? fallback)?['order'];
  if (order is! List) return <PresetPromptToggle>[];
  return _toggles(order);
}

List<PresetPromptToggle> _toggles(List<dynamic> value) {
  return [
    for (final item in value)
      if (item is Map)
        PresetPromptToggle(
          identifier: item['identifier']?.toString() ?? '',
          enabled: item['enabled'] is bool ? item['enabled'] as bool : true,
        ),
  ].where((entry) => entry.identifier.isNotEmpty).toList();
}

String? _promptContent(Map<String, dynamic> json, String identifier) {
  final prompts = json['prompts'];
  if (prompts is! List) return null;
  for (final item in prompts) {
    if (item is! Map) continue;
    if (item['identifier']?.toString() != identifier) continue;
    if (!item.containsKey('content')) return null;
    return item['content'].toString();
  }
  return null;
}

String? _stringOrNull(Object? value) => value?.toString();

double _double(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? fallback;
}

int _int(Object? value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}
