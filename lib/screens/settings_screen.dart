import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../logic/preset_importer.dart';
import '../models/app_settings.dart';
import '../models/sampler_preset.dart';
import '../models/tag_visual_rule.dart';
import '../models/user_persona.dart';
import '../platform/host.dart';
import '../plugins/plugin_registry.dart';
import '../services/llm_client.dart';
import '../state/tavern_scope.dart';
import '../widgets/io.dart';
import '../widgets/tag_visual_section.dart';
import 'local_file_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final _llm = LlmClient();
  late final TextEditingController _base;
  late final TextEditingController _key;
  late final TextEditingController _model;
  late final TextEditingController _presetName;
  late final TextEditingController _temperature;
  late final TextEditingController _topP;
  late final TextEditingController _maxTokens;
  late final TextEditingController _history;
  late final TextEditingController _historyChars;
  late final TextEditingController _scanDepth;
  late final TextEditingController _loreBudget;
  late final TextEditingController _recursion;
  late final TextEditingController _main;
  late final TextEditingController _post;
  late final TextEditingController _continuePrompt;
  late bool _recursive;
  late bool _whole;
  late bool _case;
  late bool _groupScore;
  late bool _names;
  late bool _merge;
  late bool _stream;
  late bool _showReasoning;
  late String _postProcessing;
  late int _strategy;
  late String _fontSize;
  late List<TagVisualRule> _tagRules;
  late String _activePresetId;
  late String _defaultPersonaId;
  late List<SamplerPreset> _presets;
  late List<UserPersona> _personas;
  late Map<String, dynamic> _plugins;
  Timer? _timer;
  var _testing = false;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _fill(TavernScope.of(context).settings);
  }

  void _fill(AppSettings settings) {
    final preset = settings.activePreset!;
    final persona = settings.defaultPersona!;
    _base = TextEditingController(text: settings.apiBaseUrl);
    _key = TextEditingController(text: settings.apiKey);
    _model = TextEditingController(text: settings.model);
    _presetName = TextEditingController(text: preset.name);
    _temperature = TextEditingController(text: preset.temperature.toString());
    _topP = TextEditingController(text: preset.topP.toString());
    _maxTokens = TextEditingController(text: preset.maxTokens.toString());
    _history = TextEditingController(text: settings.maxHistoryMessages.toString());
    _historyChars = TextEditingController(text: settings.historyCharBudget.toString());
    _scanDepth = TextEditingController(text: settings.scanDepth.toString());
    _loreBudget = TextEditingController(text: settings.loreBudgetChars.toString());
    _recursion = TextEditingController(text: settings.maxRecursion.toString());
    _main = TextEditingController(text: preset.mainPrompt);
    _post = TextEditingController(text: preset.postHistoryPrompt);
    _continuePrompt = TextEditingController(text: preset.continuePrompt);
    _recursive = settings.recursiveScan;
    _whole = settings.matchWholeWords;
    _case = settings.caseSensitive;
    _groupScore = settings.useGroupScoring;
    _names = preset.namesInChat;
    _merge = preset.mergeSystem;
    _stream = preset.stream;
    _showReasoning = preset.showReasoning;
    _postProcessing = preset.postProcessing;
    _strategy = settings.insertionStrategy;
    _fontSize = settings.fontSize;
    _tagRules = settings.tagVisualRules.map((rule) => rule.copy()).toList();
    _activePresetId = preset.id;
    _defaultPersonaId = persona.id;
    _presets = settings.presets.map((item) => item.copy()).toList();
    _personas = settings.personas.map((item) => item.copy()).toList();
    _plugins = copyPluginSettings(settings.plugins);
    _ready = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _persist();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (_ready) {
      for (final controller in [
        _base,
        _key,
        _model,
        _presetName,
        _temperature,
        _topP,
        _maxTokens,
        _history,
        _historyChars,
        _scanDepth,
        _loreBudget,
        _recursion,
        _main,
        _post,
        _continuePrompt,
      ]) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('设置'),
          actions: [
            TextButton(onPressed: _persist, child: const Text('保存')),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: '接口'),
              Tab(text: '预设'),
              Tab(text: '用户'),
              Tab(text: '世界书'),
              Tab(text: '显示'),
              Tab(text: '插件'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _connectionPage(),
            _presetPage(),
            _personaPage(),
            _worldPage(),
            _displayPage(),
            _pluginPage(),
          ],
        ),
      ),
    );
  }

  Widget _presetPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const Text('一份预设包含采样和提示词，选择一份预设并应用于所有聊天。'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonalIcon(onPressed: _addPreset, icon: const Icon(Icons.add), label: const Text('新建')),
            FilledButton.tonalIcon(onPressed: _importPreset, icon: const Icon(Icons.file_download_outlined), label: const Text('导入 JSON')),
            FilledButton.tonalIcon(onPressed: _deletePreset, icon: const Icon(Icons.delete_outline), label: const Text('删除当前')),
          ],
        ),
        const SizedBox(height: 8),
        for (final preset in _presets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(preset.id == _activePresetId ? Icons.check_circle : Icons.circle_outlined),
            title: Text(preset.id == _activePresetId ? _presetName.text.trim().isEmpty ? preset.name : _presetName.text.trim() : preset.name),
            selected: preset.id == _activePresetId,
            onTap: () => _selectPreset(preset.id),
          ),
        const Divider(),
        _field(_presetName, '预设名称'),
        Text('采样', style: Theme.of(context).textTheme.titleMedium),
        _field(_temperature, '温度'),
        _field(_topP, 'top_p'),
        _field(_maxTokens, '最大回复 token', helper: '0 表示不传这个参数'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('流式输出'),
          value: _stream,
          onChanged: (value) => setState(() {
            _stream = value;
            _schedule();
          }),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('在对话正文前加上名字'),
          value: _names,
          onChanged: (value) => setState(() {
            _names = value;
            _schedule();
          }),
        ),
        const SizedBox(height: 8),
        Text('提示词', style: Theme.of(context).textTheme.titleMedium),
        _field(_main, '主提示', lines: 3, helper: '角色卡里的系统提示会覆盖这里。可用 {{char}} 和 {{user}}。'),
        _field(_post, '历史后指令', lines: 3),
        _field(_continuePrompt, '继续写提示', lines: 2),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('合并相邻的系统消息'),
          subtitle: Text(
            _activePreset().hasPromptOrder
                ? '对应酒馆的 squash。只合并相邻、且没有名字的系统消息。'
                : '这份预设没有提示词顺序，打开后会把系统内容和深度插入收成一条系统消息。',
          ),
          value: _merge,
          onChanged: (value) => setState(() {
            _merge = value;
            _schedule();
          }),
        ),
        if (_activePreset().hasPromptOrder)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('这份预设有 ${_activePreset().promptOrder.length} 条提示词顺序。聊天按这个顺序和每条的角色组装，再做下面的后处理。主提示和历史后指令对应其中的 main 与 jailbreak。'),
          ),
        DropdownButtonFormField<String>(
          key: ValueKey('$_activePresetId|$_postProcessing'),
          initialValue: _knownPostProcessing(_postProcessing),
          decoration: const InputDecoration(labelText: '提示词后处理'),
          items: const [
            DropdownMenuItem(value: SamplerPreset.postProcessNone, child: Text('不处理')),
            DropdownMenuItem(value: SamplerPreset.postProcessMerge, child: Text('merge：合并相邻同角色')),
            DropdownMenuItem(value: SamplerPreset.postProcessSemi, child: Text('semi：中间的系统改成用户')),
            DropdownMenuItem(value: SamplerPreset.postProcessStrict, child: Text('strict：再补占位用户消息')),
            DropdownMenuItem(value: SamplerPreset.postProcessSingle, child: Text('single：全部收成用户消息')),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _postProcessing = value;
              _schedule();
            });
          },
        ),
      ],
    );
  }

  Widget _personaPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const Text('可以准备多个人设。带星号的是默认，新聊天和提示词里的 {{user}} 都用这一位。'),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(onPressed: _addPersona, icon: const Icon(Icons.person_add_alt), label: const Text('新建用户角色')),
        const SizedBox(height: 8),
        for (final persona in _personas)
          Card(
            child: ListTile(
              leading: Icon(persona.id == _defaultPersonaId ? Icons.star : Icons.star_outline),
              title: Text(persona.name.trim().isEmpty ? '未命名' : persona.name),
              subtitle: Text(
                persona.description.trim().isEmpty ? '还没有人设描述' : persona.description.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _editPersona(persona),
              trailing: persona.id == _defaultPersonaId
                  ? const Text('默认')
                  : TextButton(onPressed: () => _makeDefault(persona.id), child: const Text('设为默认')),
            ),
          ),
      ],
    );
  }

  Widget _connectionPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(settingsApiHint(currentHost())),
        const SizedBox(height: 12),
        _field(_base, '接口地址', hint: 'https://api.openai.com/v1'),
        _field(_key, 'API Key', obscure: true, helper: '本地服务如果不要密钥，可以留空'),
        _field(_model, '模型名', hint: 'deepseek-chat'),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: _testing ? null : _test,
            icon: _testing
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.link),
            label: const Text('测试连接并选择模型'),
          ),
        ),
      ],
    );
  }

  Widget _worldPage() {
    final controller = TavernScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _field(_scanDepth, '扫描最近几条消息'),
        _field(_loreBudget, '世界书字符预算', helper: '0 表示不限制'),
        _field(_history, '发送最近几条聊天'),
        _field(_historyChars, '聊天字符预算', helper: '超出后丢掉更早的消息。0 表示不限制'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('递归扫描'),
          subtitle: const Text('一条世界书的正文如果提到别的关键词，就继续触发'),
          value: _recursive,
          onChanged: (value) => setState(() {
            _recursive = value;
            _schedule();
          }),
        ),
        _field(_recursion, '最多扫描几轮', helper: '含第一次。0 表示不封顶'),
        DropdownButtonFormField<int>(
          key: ValueKey(_strategy),
          initialValue: _strategy,
          decoration: const InputDecoration(labelText: '角色世界书和全局世界书怎么排'),
          items: const [
            DropdownMenuItem(value: AppSettings.insertionCharacterFirst, child: Text('角色世界书优先')),
            DropdownMenuItem(value: AppSettings.insertionGlobalFirst, child: Text('全局世界书优先')),
            DropdownMenuItem(value: AppSettings.insertionEvenly, child: Text('按顺序混在一起')),
          ],
          onChanged: (value) => setState(() {
            _strategy = value ?? AppSettings.insertionCharacterFirst;
            _schedule();
          }),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('默认整词匹配'),
          value: _whole,
          onChanged: (value) => setState(() {
            _whole = value;
            _schedule();
          }),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('默认区分大小写'),
          value: _case,
          onChanged: (value) => setState(() {
            _case = value;
            _schedule();
          }),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('分组时按命中次数筛'),
          value: _groupScore,
          onChanged: (value) => setState(() {
            _groupScore = value;
            _schedule();
          }),
        ),
        const SizedBox(height: 8),
        Text('全局世界书', style: Theme.of(context).textTheme.titleMedium),
        const Text('这些书会加进每一次聊天，不必绑到角色上。'),
        const SizedBox(height: 8),
        if (controller.worlds.isEmpty)
          const Text('还没有世界书。')
        else
          Wrap(
            spacing: 8,
            children: [
              for (final world in controller.worlds)
                FilterChip(
                  label: Text(world.name),
                  selected: controller.settings.globalWorldIds.contains(world.id),
                  onSelected: (selected) {
                    final ids = controller.settings.globalWorldIds;
                    if (selected) {
                      if (!ids.contains(world.id)) ids.add(world.id);
                    } else {
                      ids.remove(world.id);
                    }
                    setState(_schedule);
                  },
                ),
            ],
          ),
      ],
    );
  }

  Widget _displayPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text('字体大小', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: [
            for (final choice in AppSettings.fontSizeChoices)
              ButtonSegment(value: choice.id, label: Text(choice.name)),
          ],
          selected: {_fontSize},
          onSelectionChanged: (value) => setState(() {
            _fontSize = value.first;
            _schedule();
          }),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('显示思维链'),
          subtitle: const Text('关闭后，气泡里不再显示模型的推理过程。这个开关记在当前预设里。'),
          value: _showReasoning,
          onChanged: (value) => setState(() {
            _showReasoning = value;
            _schedule();
          }),
        ),
        const SizedBox(height: 16),
        TagVisualSection(
          rules: _tagRules,
          newId: () => TavernScope.of(context).newId(),
          onChanged: (next) {
            setState(() => _tagRules = next);
            _schedule();
          },
        ),
      ],
    );
  }

  Widget _pluginPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        for (final plugin in installedPlugins) ...[
          plugin.buildSettings(
            raw: _plugins[plugin.id],
            onChanged: (value) => _setPlugin(plugin.id, value),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  void _setPlugin(String id, Map<String, dynamic> value) {
    setState(() => _plugins[id] = value);
    _schedule();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    String? helper,
    int lines = 1,
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        minLines: obscure ? 1 : lines,
        maxLines: obscure ? 1 : lines,
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, alignLabelWithHint: lines > 1),
        onChanged: (_) {
          setState(() {});
          _schedule();
        },
      ),
    );
  }

  String _knownPostProcessing(String value) {
    switch (value) {
      case SamplerPreset.postProcessMerge:
      case SamplerPreset.postProcessSemi:
      case SamplerPreset.postProcessStrict:
      case SamplerPreset.postProcessSingle:
        return value;
      default:
        return SamplerPreset.postProcessNone;
    }
  }

  SamplerPreset _activePreset() {
    for (final preset in _presets) {
      if (preset.id == _activePresetId) return preset;
    }
    return _presets.first;
  }

  UserPersona _defaultPersona() {
    for (final persona in _personas) {
      if (persona.id == _defaultPersonaId) return persona;
    }
    return _personas.first;
  }

  void _captureActive() {
    final preset = _activePreset();
    double number(TextEditingController controller, double fallback) => double.tryParse(controller.text.trim()) ?? fallback;
    int integer(TextEditingController controller, int fallback) => int.tryParse(controller.text.trim()) ?? fallback;
    preset.name = _presetName.text.trim().isEmpty ? '未命名预设' : _presetName.text.trim();
    preset.temperature = number(_temperature, preset.temperature);
    preset.topP = number(_topP, preset.topP);
    preset.maxTokens = integer(_maxTokens, preset.maxTokens);
    preset.stream = _stream;
    preset.showReasoning = _showReasoning;
    preset.namesInChat = _names;
    preset.mergeSystem = _merge;
    preset.postProcessing = _postProcessing;
    preset.mainPrompt = _main.text.trim().isEmpty ? AppSettings.defaultMainPrompt : _main.text;
    preset.postHistoryPrompt = _post.text;
    preset.continuePrompt = _continuePrompt.text.trim().isEmpty ? AppSettings.defaultContinuePrompt : _continuePrompt.text;
    preset.syncEditablePrompts();
  }

  void _loadActive() {
    final preset = _activePreset();
    _presetName.text = preset.name;
    _temperature.text = preset.temperature.toString();
    _topP.text = preset.topP.toString();
    _maxTokens.text = preset.maxTokens.toString();
    _main.text = preset.mainPrompt;
    _post.text = preset.postHistoryPrompt;
    _continuePrompt.text = preset.continuePrompt;
    _stream = preset.stream;
    _showReasoning = preset.showReasoning;
    _names = preset.namesInChat;
    _merge = preset.mergeSystem;
    _postProcessing = preset.postProcessing;
  }

  void _selectPreset(String id) {
    if (id == _activePresetId) return;
    _captureActive();
    setState(() {
      _activePresetId = id;
      _loadActive();
    });
    _schedule();
  }

  void _addPreset() {
    _captureActive();
    final source = _activePreset();
    final created = source.copy()
      ..id = TavernScope.of(context).newId()
      ..name = '未命名预设';
    setState(() {
      _presets.add(created);
      _activePresetId = created.id;
      _loadActive();
    });
    _schedule();
  }

  Future<void> _deletePreset() async {
    if (_presets.length < 2) {
      showNotice(context, '至少留一份预设');
      return;
    }
    final ok = await confirmDelete(context, '删除预设「${_activePreset().name}」？');
    if (!ok || !mounted) return;
    setState(() {
      _presets.removeWhere((preset) => preset.id == _activePresetId);
      _activePresetId = _presets.first.id;
      _loadActive();
    });
    _schedule();
  }

  Future<void> _importPreset() async {
    final picked = await pickImportFile(context, allowPng: false);
    if (picked == null || !mounted) return;
    final SamplerPreset imported;
    try {
      imported = importSamplerPresetText(
        utf8.decode(picked.bytes, allowMalformed: true),
        id: TavernScope.of(context).newId(),
        fallbackName: picked.stem,
      );
    } catch (error) {
      if (mounted) showNotice(context, '无法导入：$error');
      return;
    }
    final clash = _presets.where((preset) => preset.name == imported.name).toList();
    if (clash.isNotEmpty) {
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('已经有「${imported.name}」'),
          content: const Text('用这份文件覆盖同名预设，还是另存一份？'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('另存')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('覆盖')),
          ],
        ),
      );
      if (!mounted || overwrite == null) return;
      if (overwrite) {
        _captureActive();
        final target = clash.first;
        target.overwriteFrom(imported);
        setState(() {
          _activePresetId = target.id;
          _loadActive();
        });
        _schedule();
        if (mounted) showNotice(context, '已覆盖 ${target.name}。接口和密钥没有改。');
        return;
      }
      imported.name = '${imported.name} 副本';
    }
    _captureActive();
    setState(() {
      _presets.add(imported);
      _activePresetId = imported.id;
      _loadActive();
    });
    _schedule();
    if (mounted) showNotice(context, '已导入 ${imported.name}。接口和密钥没有改。');
  }

  Future<void> _addPersona() async {
    final created = UserPersona(id: TavernScope.of(context).newId(), name: '新角色', description: '');
    final saved = await _openPersona(created, isNew: true);
    if (saved == null || !mounted) return;
    setState(() => _personas.add(saved));
    _schedule();
  }

  Future<void> _editPersona(UserPersona persona) async {
    final saved = await _openPersona(persona.copy(), isNew: false);
    if (!mounted || saved == null) return;
    if (saved.id.isEmpty) {
      if (_personas.length < 2) {
        showNotice(context, '至少留一个用户角色');
        return;
      }
      setState(() {
        _personas.removeWhere((item) => item.id == persona.id);
        if (_defaultPersonaId == persona.id) _defaultPersonaId = _personas.first.id;
      });
    } else {
      final index = _personas.indexWhere((item) => item.id == persona.id);
      if (index >= 0) _personas[index] = saved;
      setState(() {});
    }
    _schedule();
  }

  Future<UserPersona?> _openPersona(UserPersona persona, {required bool isNew}) {
    return Navigator.push<UserPersona>(
      context,
      MaterialPageRoute(builder: (context) => _PersonaEditPage(persona: persona, isNew: isNew, canDelete: _personas.length > 1)),
    );
  }

  void _makeDefault(String id) {
    setState(() => _defaultPersonaId = id);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), _persist);
  }

  AppSettings _read() {
    _captureActive();
    final current = TavernScope.of(context).settings;
    final preset = _activePreset();
    final persona = _defaultPersona();
    int integer(TextEditingController controller, int fallback) => int.tryParse(controller.text.trim()) ?? fallback;
    return AppSettings(
      apiBaseUrl: _base.text.trim(),
      apiKey: _key.text.trim(),
      model: _model.text.trim(),
      temperature: preset.temperature,
      topP: preset.topP,
      maxTokens: preset.maxTokens,
      maxHistoryMessages: integer(_history, 40),
      historyCharBudget: integer(_historyChars, 32000),
      scanDepth: integer(_scanDepth, 4),
      loreBudgetChars: integer(_loreBudget, 8000),
      recursiveScan: _recursive,
      maxRecursion: integer(_recursion, 3),
      insertionStrategy: _strategy,
      matchWholeWords: _whole,
      caseSensitive: _case,
      useGroupScoring: _groupScore,
      userName: persona.name.trim().isEmpty ? '你' : persona.name.trim(),
      persona: persona.description,
      mainPrompt: preset.mainPrompt,
      postHistoryPrompt: preset.postHistoryPrompt,
      continuePrompt: preset.continuePrompt,
      namesInChat: preset.namesInChat,
      mergeSystem: preset.mergeSystem,
      stream: preset.stream,
      showReasoning: preset.showReasoning,
      fontSize: _fontSize,
      tagVisualRules: _tagRules.map((rule) => rule.copy()).toList(),
      activePresetId: preset.id,
      defaultPersonaId: persona.id,
      globalWorldIds: List<String>.of(current.globalWorldIds),
      presets: _presets.map((item) => item.copy()).toList(),
      personas: _personas.map((item) => item.copy()).toList(),
      plugins: _plugins,
    );
  }

  Future<void> _persist() async {
    if (!mounted || !_ready) return;
    await TavernScope.of(context).saveSettings(_read());
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      final models = await _llm.listModels(_read());
      if (!mounted) return;
      if (models.isEmpty) {
        showNotice(context, '连上了，但没有返回模型');
        return;
      }
      final picked = await showDialog<String>(
        context: context,
        builder: (context) => _ModelDialog(models),
      );
      if (!mounted) return;
      if (picked != null) {
        _model.text = picked;
        await _persist();
        if (mounted) showNotice(context, '已选用 $picked');
      } else {
        showNotice(context, '连接成功，共 ${models.length} 个模型');
      }
    } on LlmException catch (error) {
      if (mounted) showNotice(context, error.message);
    } catch (error) {
      if (mounted) showNotice(context, '$error');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }
}

class _PersonaEditPage extends StatefulWidget {
  const _PersonaEditPage({required this.persona, required this.isNew, required this.canDelete});

  final UserPersona persona;
  final bool isNew;
  final bool canDelete;

  @override
  State<_PersonaEditPage> createState() => _PersonaEditPageState();
}

class _PersonaEditPageState extends State<_PersonaEditPage> {
  late final TextEditingController _name = TextEditingController(text: widget.persona.name);
  late final TextEditingController _description = TextEditingController(text: widget.persona.description);

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _save() {
    widget.persona.name = _name.text.trim().isEmpty ? '未命名' : _name.text.trim();
    widget.persona.description = _description.text;
    Navigator.pop(context, widget.persona);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? '新用户角色' : '编辑用户角色'),
        actions: [
          TextButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: '名字'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: '人设',
              alignLabelWithHint: true,
              helperText: '会放进提示词里的用户描述，对应酒馆的 Persona Description。',
            ),
          ),
          if (!widget.isNew && widget.canDelete) ...[
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, UserPersona(id: '', name: '', description: '')),
              child: const Text('删除这个用户角色'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModelDialog extends StatefulWidget {
  const _ModelDialog(this.models);

  final List<String> models;

  @override
  State<_ModelDialog> createState() => _ModelDialogState();
}

class _ModelDialogState extends State<_ModelDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final models = widget.models.where((model) => model.toLowerCase().contains(_query.toLowerCase())).toList();
    return AlertDialog(
      title: const Text('选择模型'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(hintText: '筛选'),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: models.length,
                itemBuilder: (context, index) => ListTile(
                  title: Text(models[index]),
                  onTap: () => Navigator.pop(context, models[index]),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
      ],
    );
  }
}
