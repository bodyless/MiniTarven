/// A named bundle of sampling and prompt settings.
///
/// SillyTavern OpenAI presets map onto these fields. Connection details
/// (address, key, model name) stay outside the preset.
class SamplerPreset {
  SamplerPreset({
    required this.id,
    required this.name,
    this.temperature = 0.9,
    this.topP = 1,
    this.maxTokens = 1024,
    this.stream = true,
    this.showReasoning = true,
    this.namesBehavior = namesDefault,
    this.namesInChat = false,
    this.mergeSystem = false,
    this.mainPrompt = defaultMainPrompt,
    this.postHistoryPrompt = '',
    this.continuePrompt = defaultContinuePrompt,
    this.postProcessing = postProcessNone,
    this.wiFormat = '',
    this.scenarioFormat = '',
    this.personalityFormat = '',
    this.newChatPrompt = '',
    this.newGroupChatPrompt = defaultNewGroupChatPrompt,
    this.groupNudgePrompt = defaultGroupNudgePrompt,
    this.newExampleChatPrompt = '',
    this.sendIfEmpty = '',
    List<PresetPrompt>? prompts,
    List<PresetPromptToggle>? promptOrder,
  })  : prompts = prompts ?? <PresetPrompt>[],
        promptOrder = promptOrder ?? <PresetPromptToggle>[];

  static const defaultMainPrompt = '写下{{char}}在与{{user}}的虚构对话中的下一句回复。';
  static const defaultContinuePrompt = '继续{{char}}刚才的回复，直接接着写，不要重复已经出现过的内容。';
  static const defaultNewGroupChatPrompt = '[开始一段新的群聊。群成员：{{group}}]';
  static const defaultGroupNudgePrompt = '[只以{{char}}的身份写下下一句回复。]';

  /// 酒馆 `names_behavior`。一对一里 0 和 -1 都不加名字。群聊里 0 会给角色消息加上说话人的名字。
  static const namesNone = -1;
  static const namesDefault = 0;
  static const namesCompletion = 1;
  static const namesContent = 2;

  static const postProcessNone = '';
  static const postProcessMerge = 'merge';
  static const postProcessSemi = 'semi';
  static const postProcessStrict = 'strict';
  static const postProcessSingle = 'single';

  String id;
  String name;
  double temperature;
  double topP;
  int maxTokens;
  bool stream;
  bool showReasoning;

  /// 酒馆的名字行为。内容前缀见 [namesInChat]。
  int namesBehavior;
  bool namesInChat;
  bool mergeSystem;
  String mainPrompt;
  String postHistoryPrompt;
  String continuePrompt;

  /// 酒馆 `custom_prompt_post_processing`。空字符串表示不处理。
  String postProcessing;
  String wiFormat;
  String scenarioFormat;
  String personalityFormat;
  String newChatPrompt;
  String newGroupChatPrompt;
  String groupNudgePrompt;
  String newExampleChatPrompt;
  String sendIfEmpty;
  List<PresetPrompt> prompts;
  List<PresetPromptToggle> promptOrder;

  /// 有顺序表时，聊天按表组装，不再用写死的一条系统消息。
  bool get hasPromptOrder => promptOrder.isNotEmpty;

  /// 设置页改过主提示或历史后指令后，写回提示词表里的对应条目。
  void syncEditablePrompts() {
    _writePrompt('main', mainPrompt);
    _writePrompt('jailbreak', postHistoryPrompt);
  }

  void _writePrompt(String identifier, String content) {
    for (final prompt in prompts) {
      if (prompt.identifier == identifier && !prompt.marker) {
        prompt.content = content;
      }
    }
  }

  /// 覆盖同名预设时保留原来的 id 和名字，其余字段换成导入结果。
  void overwriteFrom(SamplerPreset imported) {
    temperature = imported.temperature;
    topP = imported.topP;
    maxTokens = imported.maxTokens;
    stream = imported.stream;
    showReasoning = imported.showReasoning;
    namesBehavior = imported.namesBehavior;
    namesInChat = imported.namesInChat;
    mergeSystem = imported.mergeSystem;
    mainPrompt = imported.mainPrompt;
    postHistoryPrompt = imported.postHistoryPrompt;
    continuePrompt = imported.continuePrompt;
    postProcessing = imported.postProcessing;
    wiFormat = imported.wiFormat;
    scenarioFormat = imported.scenarioFormat;
    personalityFormat = imported.personalityFormat;
    newChatPrompt = imported.newChatPrompt;
    newGroupChatPrompt = imported.newGroupChatPrompt;
    groupNudgePrompt = imported.groupNudgePrompt;
    newExampleChatPrompt = imported.newExampleChatPrompt;
    sendIfEmpty = imported.sendIfEmpty;
    prompts = imported.prompts.map((prompt) => prompt.copy()).toList();
    promptOrder = imported.promptOrder.map((entry) => entry.copy()).toList();
  }

  SamplerPreset copy() => SamplerPreset.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'temperature': temperature,
        'topP': topP,
        'maxTokens': maxTokens,
        'stream': stream,
        'showReasoning': showReasoning,
        'namesBehavior': namesBehavior,
        'namesInChat': namesInChat,
        'mergeSystem': mergeSystem,
        'mainPrompt': mainPrompt,
        'postHistoryPrompt': postHistoryPrompt,
        'continuePrompt': continuePrompt,
        'postProcessing': postProcessing,
        'wiFormat': wiFormat,
        'scenarioFormat': scenarioFormat,
        'personalityFormat': personalityFormat,
        'newChatPrompt': newChatPrompt,
        'newGroupChatPrompt': newGroupChatPrompt,
        'groupNudgePrompt': groupNudgePrompt,
        'newExampleChatPrompt': newExampleChatPrompt,
        'sendIfEmpty': sendIfEmpty,
        'prompts': prompts.map((prompt) => prompt.toJson()).toList(),
        'promptOrder': promptOrder.map((entry) => entry.toJson()).toList(),
      };

  factory SamplerPreset.fromJson(Map<String, dynamic> json) {
    final defaults = SamplerPreset(id: '', name: '未命名预设');
    return SamplerPreset(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? defaults.name).toString(),
      temperature: _asDouble(json['temperature'], defaults.temperature),
      topP: _asDouble(json['topP'], defaults.topP),
      maxTokens: _asInt(json['maxTokens'], defaults.maxTokens),
      stream: json['stream'] is bool ? json['stream'] as bool : defaults.stream,
      showReasoning: json['showReasoning'] is bool ? json['showReasoning'] as bool : defaults.showReasoning,
      namesBehavior: _asInt(json['namesBehavior'], defaults.namesBehavior),
      namesInChat: json['namesInChat'] is bool ? json['namesInChat'] as bool : defaults.namesInChat,
      mergeSystem: json['mergeSystem'] is bool ? json['mergeSystem'] as bool : defaults.mergeSystem,
      mainPrompt: (json['mainPrompt'] ?? defaults.mainPrompt).toString(),
      postHistoryPrompt: (json['postHistoryPrompt'] ?? '').toString(),
      continuePrompt: (json['continuePrompt'] ?? defaults.continuePrompt).toString(),
      postProcessing: normalizePostProcessing((json['postProcessing'] ?? '').toString()),
      wiFormat: (json['wiFormat'] ?? '').toString(),
      scenarioFormat: (json['scenarioFormat'] ?? '').toString(),
      personalityFormat: (json['personalityFormat'] ?? '').toString(),
      newChatPrompt: (json['newChatPrompt'] ?? '').toString(),
      newGroupChatPrompt: (json['newGroupChatPrompt'] ?? defaults.newGroupChatPrompt).toString(),
      groupNudgePrompt: (json['groupNudgePrompt'] ?? defaults.groupNudgePrompt).toString(),
      newExampleChatPrompt: (json['newExampleChatPrompt'] ?? '').toString(),
      sendIfEmpty: (json['sendIfEmpty'] ?? '').toString(),
      prompts: _prompts(json['prompts']),
      promptOrder: _promptOrder(json['promptOrder']),
    );
  }
}

/// 提示词表里的一条。标记条目的正文在组装时另填。
class PresetPrompt {
  PresetPrompt({
    required this.identifier,
    this.name = '',
    this.role = 'system',
    this.content = '',
    this.marker = false,
    this.systemPrompt = false,
    this.injectionPosition = injectionRelative,
    this.injectionDepth = defaultInjectionDepth,
    this.injectionOrder = defaultInjectionOrder,
    this.forbidOverrides = false,
    List<String>? triggers,
  }) : triggers = triggers ?? <String>[];

  static const injectionRelative = 0;
  static const injectionAbsolute = 1;
  static const defaultInjectionDepth = 4;
  static const defaultInjectionOrder = 100;

  String identifier;
  String name;
  String role;
  String content;
  bool marker;
  bool systemPrompt;
  int injectionPosition;
  int injectionDepth;
  int injectionOrder;
  bool forbidOverrides;
  List<String> triggers;

  bool get isAbsolute => injectionPosition == injectionAbsolute;

  /// 空的触发列表表示每次生成都带上。
  bool triggersOn(String generationType) {
    if (triggers.isEmpty) return true;
    return triggers.contains(generationType);
  }

  PresetPrompt copy() => PresetPrompt.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'identifier': identifier,
        'name': name,
        'role': role,
        'content': content,
        'marker': marker,
        'systemPrompt': systemPrompt,
        'injectionPosition': injectionPosition,
        'injectionDepth': injectionDepth,
        'injectionOrder': injectionOrder,
        'forbidOverrides': forbidOverrides,
        'triggers': triggers,
      };

  factory PresetPrompt.fromJson(Map<String, dynamic> json) {
    return PresetPrompt(
      identifier: (json['identifier'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: _role(json['role']),
      content: (json['content'] ?? '').toString(),
      marker: json['marker'] == true,
      systemPrompt: json['systemPrompt'] == true || json['system_prompt'] == true,
      injectionPosition: _asInt(json['injectionPosition'] ?? json['injection_position'], injectionRelative),
      injectionDepth: _asInt(json['injectionDepth'] ?? json['injection_depth'], defaultInjectionDepth),
      injectionOrder: _asInt(json['injectionOrder'] ?? json['injection_order'], defaultInjectionOrder),
      forbidOverrides: json['forbidOverrides'] == true || json['forbid_overrides'] == true,
      triggers: _stringList(json['triggers'] ?? json['injection_trigger']),
    );
  }
}

class PresetPromptToggle {
  PresetPromptToggle({required this.identifier, this.enabled = true});

  String identifier;
  bool enabled;

  PresetPromptToggle copy() => PresetPromptToggle(identifier: identifier, enabled: enabled);

  Map<String, dynamic> toJson() => {
        'identifier': identifier,
        'enabled': enabled,
      };

  factory PresetPromptToggle.fromJson(Map<String, dynamic> json) {
    return PresetPromptToggle(
      identifier: (json['identifier'] ?? '').toString(),
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
    );
  }
}

/// 酒馆把 `claude` 并进 `merge`，带 tools 的变体在没有工具调用时按同名基础类型处理。
String normalizePostProcessing(String raw) {
  switch (raw.trim()) {
    case 'claude':
    case SamplerPreset.postProcessMerge:
    case 'merge_tools':
      return SamplerPreset.postProcessMerge;
    case SamplerPreset.postProcessSemi:
    case 'semi_tools':
      return SamplerPreset.postProcessSemi;
    case SamplerPreset.postProcessStrict:
    case 'strict_tools':
      return SamplerPreset.postProcessStrict;
    case SamplerPreset.postProcessSingle:
      return SamplerPreset.postProcessSingle;
    default:
      return SamplerPreset.postProcessNone;
  }
}

String _role(Object? value) {
  final role = value?.toString() ?? '';
  switch (role) {
    case 'user':
    case 'assistant':
    case 'system':
      return role;
    default:
      return 'system';
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return <String>[];
  return [for (final item in value) item.toString()];
}

List<PresetPrompt> _prompts(Object? value) {
  if (value is! List) return <PresetPrompt>[];
  return [
    for (final item in value)
      if (item is Map) PresetPrompt.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry))),
  ];
}

List<PresetPromptToggle> _promptOrder(Object? value) {
  if (value is! List) return <PresetPromptToggle>[];
  return [
    for (final item in value)
      if (item is Map) PresetPromptToggle.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry))),
  ];
}

double _asDouble(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? fallback;
}

int _asInt(Object? value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}
