import 'package:flutter/material.dart';

import '../models/character_card.dart';
import '../platform/host.dart';
import '../state/tavern_controller.dart';
import '../widgets/character_export.dart';
import '../widgets/io.dart';
import 'avatar_crop_screen.dart';

class CharacterEditScreen extends StatefulWidget {
  const CharacterEditScreen({super.key, required this.controller, required this.card});

  final TavernController controller;
  final CharacterCard card;

  @override
  State<CharacterEditScreen> createState() => _CharacterEditScreenState();
}

class _CharacterEditScreenState extends State<CharacterEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _personality;
  late final TextEditingController _scenario;
  late final TextEditingController _first;
  late final TextEditingController _example;
  late final TextEditingController _system;
  late final TextEditingController _post;
  late final TextEditingController _notes;
  late final TextEditingController _tags;
  late final TextEditingController _creator;
  late final TextEditingController _version;
  late final TextEditingController _depthPrompt;
  late final TextEditingController _depth;
  late final List<TextEditingController> _greetings;
  late Set<String> _linked;
  String? _embedded;
  int _depthRole = 0;
  var _saving = false;
  var _portraitTick = 0;

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _name = TextEditingController(text: card.name);
    _description = TextEditingController(text: card.description);
    _personality = TextEditingController(text: card.personality);
    _scenario = TextEditingController(text: card.scenario);
    _first = TextEditingController(text: card.firstMes);
    _example = TextEditingController(text: card.mesExample);
    _system = TextEditingController(text: card.systemPrompt);
    _post = TextEditingController(text: card.postHistory);
    _notes = TextEditingController(text: card.creatorNotes);
    _tags = TextEditingController(text: card.tags.join(', '));
    _creator = TextEditingController(text: card.creator);
    _version = TextEditingController(text: card.characterVersion);
    final note = card.depthNote;
    _depthPrompt = TextEditingController(text: note?.prompt ?? '');
    _depth = TextEditingController(text: '${note?.depth ?? 4}');
    _depthRole = note?.role ?? 0;
    _greetings = [for (final greeting in card.alternateGreetings) TextEditingController(text: greeting)];
    _linked = card.linkedWorldIds.toSet();
    _embedded = card.embeddedWorldId != null && _linked.contains(card.embeddedWorldId) ? card.embeddedWorldId : null;
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _description,
      _personality,
      _scenario,
      _first,
      _example,
      _system,
      _post,
      _notes,
      _tags,
      _creator,
      _version,
      _depthPrompt,
      _depth,
      ..._greetings,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final worlds = widget.controller.worlds;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _save(close: true);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('编辑角色'),
          actions: [
            PopupMenuButton<String>(
              tooltip: '导出',
              onSelected: _export,
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'json', child: Text('导出 JSON')),
                PopupMenuItem(value: 'png', child: Text('导出 PNG 角色卡')),
              ],
              icon: const Icon(Icons.file_upload_outlined),
            ),
            IconButton(
              tooltip: '保存',
              onPressed: _saving ? null : () => _save(close: false),
              icon: const Icon(Icons.save_outlined),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            _portrait(),
            _field('名字', _name, lines: 1),
            _field('描述', _description, lines: 6),
            _field('性格', _personality, lines: 4),
            _field('场景', _scenario, lines: 4),
            _field('开场白', _first, lines: 4),
            _greetingSection(),
            _field('对话示例', _example, lines: 6, helper: '可用 {{char}} 和 {{user}}。<START> 会当成示例对话的分隔。'),
            _field('系统提示', _system, lines: 4, helper: '填写后会覆盖设置里的主提示。写 {{original}} 可以保留原来的主提示。'),
            _field('历史后指令', _post, lines: 3, helper: '放在对话记录之后，用来压住文风或格式。'),
            _field('创作者备注', _notes, lines: 3, helper: '默认不进提示词，只在世界书条目勾了“扫描创作者备注”时参与匹配。'),
            _field('标签', _tags, lines: 1, helper: '用逗号分隔'),
            const SizedBox(height: 8),
            Text('绑定世界书', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('角色绑定的世界书会参与这次聊天。全局世界书在设置里另选。'),
            const SizedBox(height: 8),
            if (worlds.isEmpty)
              const Text('还没有世界书。')
            else
              Wrap(
                spacing: 8,
                children: [
                  for (final world in worlds)
                    FilterChip(
                      label: Text(world.name),
                      selected: _linked.contains(world.id),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _linked.add(world.id);
                        } else {
                          _linked.remove(world.id);
                          if (_embedded == world.id) _embedded = null;
                        }
                      }),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _embedded,
              decoration: const InputDecoration(labelText: '导出角色卡时写入的世界书'),
              items: [
                const DropdownMenuItem(value: null, child: Text('不写入')),
                for (final id in _linked)
                  DropdownMenuItem(value: id, child: Text(_worldName(id))),
              ],
              onChanged: (value) => setState(() => _embedded = value),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('更多'),
              children: [
                _field('深度提示', _depthPrompt, lines: 4, helper: '按深度插进对话，常用来放角色备注。'),
                _field('深度', _depth, lines: 1),
                DropdownButtonFormField<int>(
                  initialValue: _depthRole,
                  decoration: const InputDecoration(labelText: '深度提示身份'),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('系统')),
                    DropdownMenuItem(value: 1, child: Text('用户')),
                    DropdownMenuItem(value: 2, child: Text('角色')),
                  ],
                  onChanged: (value) => setState(() => _depthRole = value ?? 0),
                ),
                _field('作者', _creator, lines: 1),
                _field('版本', _version, lines: 1),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _greetingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('备用开场白', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: () => setState(() => _greetings.add(TextEditingController())),
              icon: const Icon(Icons.add),
              label: const Text('添加'),
            ),
          ],
        ),
        for (var i = 0; i < _greetings.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: TextField(controller: _greetings[i], maxLines: 3, decoration: InputDecoration(labelText: '备用 ${i + 1}'))),
                IconButton(
                  onPressed: () {
                    final removed = _greetings.removeAt(i);
                    removed.dispose();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _field(String label, TextEditingController controller, {required int lines, String? helper}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        decoration: InputDecoration(labelText: label, helperText: helper, alignLabelWithHint: lines > 1),
      ),
    );
  }

  String _worldName(String id) {
    return widget.controller.worldById(id)?.name ?? '世界书';
  }

  Future<void> _persist() async {
    final card = widget.card;
    card.name = _name.text.trim();
    card.description = _description.text;
    card.personality = _personality.text;
    card.scenario = _scenario.text;
    card.firstMes = _first.text;
    card.mesExample = _example.text;
    card.systemPrompt = _system.text;
    card.postHistory = _post.text;
    card.creatorNotes = _notes.text;
    card.creator = _creator.text.trim();
    card.characterVersion = _version.text.trim();
    card.alternateGreetings = [
      for (final greeting in _greetings) greeting.text,
    ].where((text) => text.trim().isNotEmpty).toList();
    card.tags = splitTags(_tags.text);
    card.linkedWorldIds = _linked.toList();
    card.embeddedWorldId = _embedded != null && _linked.contains(_embedded) ? _embedded : null;
    card.setDepthNote(
      prompt: _depthPrompt.text,
      depth: int.tryParse(_depth.text.trim()) ?? 4,
      role: _depthRole,
    );
    await widget.controller.saveCharacter(card);
  }

  Future<void> _save({required bool close}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _persist();
      if (!mounted) return;
      if (close) {
        Navigator.pop(context);
      } else {
        showNotice(context, '已保存');
      }
    } catch (error) {
      if (mounted) showNotice(context, '保存失败：$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _portrait() {
    final file = widget.controller.repo.characterPortrait(widget.card.id);
    final ready = file.existsSync();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 180,
            child: ready
                ? Image(key: ValueKey(_portraitTick), image: FileImage(file), fit: BoxFit.cover)
                : ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    child: const Center(child: Text('还没有角色卡背景')),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _saving ? null : _pickPortrait,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(pickPortraitLabel(currentHost())),
              ),
              if (ready)
                FilledButton.tonalIcon(
                  onPressed: _saving ? null : _chooseAvatar,
                  icon: const Icon(Icons.crop),
                  label: Text(widget.card.avatarCrop == null ? '选择头像区域' : '调整头像区域'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Future<void> _pickPortrait() async {
    try {
      await _persist();
      if (!mounted) return;
      await pickCharacterPortrait(context, widget.controller, widget.card);
      widget.card.avatarCrop = null;
      await _persist();
      if (mounted) setState(() => _portraitTick++);
    } catch (error) {
      if (mounted) showNotice(context, '$error');
    }
  }

  Future<void> _chooseAvatar() async {
    final file = widget.controller.repo.characterPortrait(widget.card.id);
    if (!file.existsSync()) return;
    final choice = await Navigator.push<AvatarCropChoice>(
      context,
      MaterialPageRoute(
        builder: (_) => AvatarCropScreen(image: FileImage(file), initial: widget.card.avatarCrop),
      ),
    );
    if (choice == null || !mounted) return;
    widget.card.avatarCrop = choice.automatic ? null : choice.crop;
    await _persist();
    if (mounted) setState(() {});
  }

  Future<void> _export(String kind) async {
    try {
      await _persist();
      if (!mounted) return;
      if (kind == 'png') {
        await exportCharacterPng(context, widget.controller, widget.card);
      } else {
        await exportCharacterJson(context, widget.controller, widget.card);
      }
    } catch (error) {
      if (mounted) showNotice(context, '导出失败：$error');
    }
  }
}

List<String> splitTags(String raw) {
  return raw.split(RegExp(r'[,，]')).map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
}
