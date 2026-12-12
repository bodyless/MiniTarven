import 'dart:convert';

import 'sampler_preset.dart';
import 'tag_visual_rule.dart';
import 'user_persona.dart';

class AppSettings {
  AppSettings({
    this.apiBaseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.temperature = 0.9,
    this.topP = 1,
    this.maxTokens = 1024,
    this.maxHistoryMessages = 40,
    this.historyCharBudget = 32000,
    this.scanDepth = 4,
    this.loreBudgetChars = 8000,
    this.recursiveScan = true,
    this.maxRecursion = 3,
    this.insertionStrategy = insertionCharacterFirst,
    this.matchWholeWords = false,
    this.caseSensitive = false,
    this.useGroupScoring = false,
    this.userName = '你',
    this.persona = '',
    this.mainPrompt = defaultMainPrompt,
    this.postHistoryPrompt = '',
    this.continuePrompt = defaultContinuePrompt,
    this.namesInChat = false,
    this.mergeSystem = false,
    this.stream = true,
    this.showReasoning = true,
    this.fontSize = fontMedium,
    this.activePresetId = '',
    this.defaultPersonaId = '',
    List<TagVisualRule>? tagVisualRules,
    List<String>? globalWorldIds,
    List<SamplerPreset>? presets,
    List<UserPersona>? personas,
    Map<String, dynamic>? plugins,
  })  : tagVisualRules = tagVisualRules ?? <TagVisualRule>[],
        globalWorldIds = globalWorldIds ?? <String>[],
        presets = presets ?? <SamplerPreset>[],
        personas = personas ?? <UserPersona>[],
        plugins = copyPluginSettings(plugins) {
    ensureCollections();
  }

  static const insertionEvenly = 0;
  static const insertionCharacterFirst = 1;
  static const insertionGlobalFirst = 2;

  static const defaultMainPrompt = SamplerPreset.defaultMainPrompt;
  static const defaultContinuePrompt = SamplerPreset.defaultContinuePrompt;

  static const fontSmall = 'small';
  static const fontMedium = 'medium';
  static const fontLarge = 'large';
  static const fontExtraLarge = 'extraLarge';

  static const textScaleSmall = 0.8;
  static const textScaleMedium = 1.0;
  static const textScaleLarge = 1.25;
  static const textScaleExtraLarge = 1.5;

  static const fontSizeChoices = <FontSizeChoice>[
    FontSizeChoice(fontSmall, '小', textScaleSmall),
    FontSizeChoice(fontMedium, '中', textScaleMedium),
    FontSizeChoice(fontLarge, '大', textScaleLarge),
    FontSizeChoice(fontExtraLarge, '特大', textScaleExtraLarge),
  ];

  String apiBaseUrl;
  String apiKey;
  String model;
  double temperature;
  double topP;
  int maxTokens;
  int maxHistoryMessages;
  int historyCharBudget;
  int scanDepth;
  int loreBudgetChars;
  bool recursiveScan;
  int maxRecursion;
  int insertionStrategy;
  bool matchWholeWords;
  bool caseSensitive;
  bool useGroupScoring;
  String userName;
  String persona;
  String mainPrompt;
  String postHistoryPrompt;
  String continuePrompt;
  bool namesInChat;
  bool mergeSystem;
  bool stream;
  bool showReasoning;
  String fontSize;
  List<TagVisualRule> tagVisualRules;
  String activePresetId;
  String defaultPersonaId;
  List<String> globalWorldIds;
  List<SamplerPreset> presets;
  List<UserPersona> personas;

  /// 各插件自己的配置。键是插件 id，值由插件解释。核心只负责原样保存。
  Map<String, dynamic> plugins;

  double get textScale {
    for (final choice in fontSizeChoices) {
      if (choice.id == fontSize) return choice.scale;
    }
    return textScaleMedium;
  }

  UserPersona? get defaultPersona {
    for (final persona in personas) {
      if (persona.id == defaultPersonaId) return persona;
    }
    return personas.isEmpty ? null : personas.first;
  }

  SamplerPreset? get activePreset {
    for (final preset in presets) {
      if (preset.id == activePresetId) return preset;
    }
    return presets.isEmpty ? null : presets.first;
  }

  AppSettings copy() => AppSettings.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'apiBaseUrl': apiBaseUrl,
        'apiKey': apiKey,
        'model': model,
        'temperature': temperature,
        'topP': topP,
        'maxTokens': maxTokens,
        'maxHistoryMessages': maxHistoryMessages,
        'historyCharBudget': historyCharBudget,
        'scanDepth': scanDepth,
        'loreBudgetChars': loreBudgetChars,
        'recursiveScan': recursiveScan,
        'maxRecursion': maxRecursion,
        'insertionStrategy': insertionStrategy,
        'matchWholeWords': matchWholeWords,
        'caseSensitive': caseSensitive,
        'useGroupScoring': useGroupScoring,
        'userName': userName,
        'persona': persona,
        'mainPrompt': mainPrompt,
        'postHistoryPrompt': postHistoryPrompt,
        'continuePrompt': continuePrompt,
        'namesInChat': namesInChat,
        'mergeSystem': mergeSystem,
        'stream': stream,
        'showReasoning': showReasoning,
        'fontSize': fontSize,
        'tagVisualRules': tagVisualRules.map((rule) => rule.toJson()).toList(),
        'activePresetId': activePresetId,
        'defaultPersonaId': defaultPersonaId,
        'globalWorldIds': globalWorldIds,
        'presets': presets.map((preset) => preset.toJson()).toList(),
        'personas': personas.map((persona) => persona.toJson()).toList(),
        'plugins': copyPluginSettings(plugins),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final defaults = AppSettings();
    return AppSettings(
      apiBaseUrl: _string(json['apiBaseUrl'], defaults.apiBaseUrl),
      apiKey: _string(json['apiKey'], defaults.apiKey),
      model: _string(json['model'], defaults.model),
      temperature: _double(json['temperature'], defaults.temperature),
      topP: _double(json['topP'], defaults.topP),
      maxTokens: _int(json['maxTokens'], defaults.maxTokens),
      maxHistoryMessages:
          _int(json['maxHistoryMessages'], defaults.maxHistoryMessages),
      historyCharBudget:
          _int(json['historyCharBudget'], defaults.historyCharBudget),
      scanDepth: _int(json['scanDepth'], defaults.scanDepth),
      loreBudgetChars: _int(json['loreBudgetChars'], defaults.loreBudgetChars),
      recursiveScan: _bool(json['recursiveScan'], defaults.recursiveScan),
      maxRecursion: _int(json['maxRecursion'], defaults.maxRecursion),
      insertionStrategy:
          _int(json['insertionStrategy'], defaults.insertionStrategy),
      matchWholeWords: _bool(json['matchWholeWords'], defaults.matchWholeWords),
      caseSensitive: _bool(json['caseSensitive'], defaults.caseSensitive),
      useGroupScoring: _bool(json['useGroupScoring'], defaults.useGroupScoring),
      userName: _string(json['userName'], defaults.userName),
      persona: _string(json['persona'], defaults.persona),
      mainPrompt: _string(json['mainPrompt'], defaults.mainPrompt),
      postHistoryPrompt:
          _string(json['postHistoryPrompt'], defaults.postHistoryPrompt),
      continuePrompt: _string(json['continuePrompt'], defaults.continuePrompt),
      namesInChat: _bool(json['namesInChat'], defaults.namesInChat),
      mergeSystem: _bool(json['mergeSystem'], defaults.mergeSystem),
      stream: _bool(json['stream'], defaults.stream),
      showReasoning: _bool(json['showReasoning'], defaults.showReasoning),
      fontSize: _fontSize(json['fontSize']),
      tagVisualRules: _tagVisualRules(json['tagVisualRules']),
      activePresetId: _string(json['activePresetId'], ''),
      defaultPersonaId: _string(json['defaultPersonaId'], ''),
      globalWorldIds: _stringList(json['globalWorldIds']),
      presets: _presets(json['presets']),
      personas: _personas(json['personas']),
      plugins: _pluginMap(json['plugins']),
    );
  }

  /// Fills the first preset and persona from older settings that only had one of each.
  void ensureCollections() {
    if (personas.isEmpty) {
      personas.add(UserPersona(
        id: 'legacy-persona',
        name: userName.trim().isEmpty ? '你' : userName.trim(),
        description: persona,
      ));
      defaultPersonaId = 'legacy-persona';
    }
    final personaItem = defaultPersona!;
    defaultPersonaId = personaItem.id;
    userName = personaItem.name.trim().isEmpty ? '你' : personaItem.name.trim();
    persona = personaItem.description;

    if (presets.isEmpty) {
      presets.add(SamplerPreset(
        id: 'legacy-preset',
        name: '默认',
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        stream: stream,
        showReasoning: showReasoning,
        namesInChat: namesInChat,
        mergeSystem: mergeSystem,
        mainPrompt: mainPrompt,
        postHistoryPrompt: postHistoryPrompt,
        continuePrompt: continuePrompt,
      ));
      activePresetId = 'legacy-preset';
    }
    final preset = activePreset!;
    activePresetId = preset.id;
    temperature = preset.temperature;
    topP = preset.topP;
    maxTokens = preset.maxTokens;
    stream = preset.stream;
    showReasoning = preset.showReasoning;
    namesInChat = preset.namesInChat;
    mergeSystem = preset.mergeSystem;
    mainPrompt = preset.mainPrompt.trim().isEmpty ? defaultMainPrompt : preset.mainPrompt;
    postHistoryPrompt = preset.postHistoryPrompt;
    continuePrompt = preset.continuePrompt.trim().isEmpty ? defaultContinuePrompt : preset.continuePrompt;
  }
}

String _string(Object? value, String fallback) {
  if (value == null) return fallback;
  return value.toString();
}

int _int(Object? value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? fallback;
}

double _double(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? fallback;
}

bool _bool(Object? value, bool fallback) {
  if (value is bool) return value;
  return fallback;
}

List<String> _stringList(Object? value) {
  if (value is! List) return <String>[];
  return value.map((e) => e.toString()).toList();
}

String _fontSize(Object? value) {
  for (final choice in AppSettings.fontSizeChoices) {
    if (choice.id == value) return choice.id;
  }
  return AppSettings.fontMedium;
}

class FontSizeChoice {
  const FontSizeChoice(this.id, this.name, this.scale);

  final String id;
  final String name;
  final double scale;
}

List<TagVisualRule> _tagVisualRules(Object? value) {
  if (value is! List) return <TagVisualRule>[];
  final rules = <TagVisualRule>[];
  for (final item in value) {
    if (item is! Map) continue;
    final rule = TagVisualRule.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry)));
    if (rule.name.isEmpty) continue;
    rules.add(rule);
  }
  return rules;
}

List<SamplerPreset> _presets(Object? value) {
  if (value is! List) return <SamplerPreset>[];
  return [
    for (final item in value)
      if (item is Map) SamplerPreset.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry))),
  ];
}

Map<String, dynamic>? _pluginMap(Object? value) {
  if (value is! Map) return null;
  return value.map((key, item) => MapEntry(key.toString(), item));
}

/// 插件配置单独拷一份，避免设置页和已保存的对象改到同一张表。
Map<String, dynamic> copyPluginSettings(Map<String, dynamic>? plugins) {
  if (plugins == null || plugins.isEmpty) return <String, dynamic>{};
  final decoded = jsonDecode(jsonEncode(plugins));
  if (decoded is! Map) return <String, dynamic>{};
  return decoded.map((key, item) => MapEntry(key.toString(), item));
}

List<UserPersona> _personas(Object? value) {
  if (value is! List) return <UserPersona>[];
  return [
    for (final item in value)
      if (item is Map) UserPersona.fromJson(item.map((key, entry) => MapEntry(key.toString(), entry))),
  ];
}
