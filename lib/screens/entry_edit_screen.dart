import 'package:flutter/material.dart';

import '../models/world_book.dart';

class EntryEditResult {
  const EntryEditResult.saved(this.entry) : deleted = false;
  const EntryEditResult.deleted() : entry = null, deleted = true;

  final WorldEntry? entry;
  final bool deleted;
}

class EntryEditScreen extends StatefulWidget {
  const EntryEditScreen({super.key, required this.entry});

  final WorldEntry entry;

  @override
  State<EntryEditScreen> createState() => _EntryEditScreenState();
}

class _EntryEditScreenState extends State<EntryEditScreen> {
  late final TextEditingController _comment;
  late final TextEditingController _keys;
  late final TextEditingController _secondary;
  late final TextEditingController _content;
  late final TextEditingController _order;
  late final TextEditingController _depth;
  late final TextEditingController _probability;
  late final TextEditingController _scanDepth;
  late final TextEditingController _group;
  late final TextEditingController _weight;
  late int _logic;
  late int _position;
  late int _role;
  late int _whole;
  late int _case;
  late bool _enabled;
  late bool _constant;
  late bool _selective;
  late bool _preventRecursion;
  late bool _excludeRecursion;
  late bool _delayUntilRecursion;
  late bool _ignoreBudget;
  late bool _groupOverride;
  late bool _matchPersona;
  late bool _matchDescription;
  late bool _matchPersonality;
  late bool _matchDepth;
  late bool _matchScenario;
  late bool _matchNotes;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _comment = TextEditingController(text: entry.comment);
    _keys = TextEditingController(text: entry.keys.join('\n'));
    _secondary = TextEditingController(text: entry.secondaryKeys.join('\n'));
    _content = TextEditingController(text: entry.content);
    _order = TextEditingController(text: '${entry.order}');
    _depth = TextEditingController(text: '${entry.depth}');
    _probability = TextEditingController(text: '${entry.probability}');
    _scanDepth = TextEditingController(text: entry.scanDepth?.toString() ?? '');
    _group = TextEditingController(text: entry.group);
    _weight = TextEditingController(text: '${entry.groupWeight}');
    _logic = entry.selectiveLogic;
    const positions = {
      WiPosition.before,
      WiPosition.after,
      WiPosition.anTop,
      WiPosition.anBottom,
      WiPosition.atDepth,
      WiPosition.emTop,
      WiPosition.emBottom,
      WiPosition.outlet,
    };
    _position = positions.contains(entry.position) ? entry.position : WiPosition.before;
    _role = entry.role;
    _whole = _tri(entry.matchWholeWords);
    _case = _tri(entry.caseSensitive);
    _enabled = entry.enabled;
    _constant = entry.constant;
    _selective = entry.selective;
    _preventRecursion = entry.preventRecursion;
    _excludeRecursion = entry.excludeRecursion;
    _delayUntilRecursion = entry.delayUntilRecursion > 0;
    _ignoreBudget = entry.ignoreBudget;
    _groupOverride = entry.groupOverride;
    _matchPersona = entry.matchPersonaDescription;
    _matchDescription = entry.matchCharacterDescription;
    _matchPersonality = entry.matchCharacterPersonality;
    _matchDepth = entry.matchCharacterDepthPrompt;
    _matchScenario = entry.matchScenario;
    _matchNotes = entry.matchCreatorNotes;
  }

  @override
  void dispose() {
    for (final controller in [_comment, _keys, _secondary, _content, _order, _depth, _probability, _scanDepth, _group, _weight]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.pop(context, EntryEditResult.saved(_apply()));
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('编辑条目'),
          actions: [
            IconButton(
              tooltip: '删除',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('删除这条世界书？'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  Navigator.pop(context, const EntryEditResult.deleted());
                }
              },
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('启用'), value: _enabled, onChanged: (value) => setState(() => _enabled = value)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('常驻'), subtitle: const Text('不看关键词，每次都放进提示词'), value: _constant, onChanged: (value) => setState(() => _constant = value)),
            TextField(controller: _comment, decoration: const InputDecoration(labelText: '备注')),
            const SizedBox(height: 12),
            TextField(controller: _keys, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: '关键词', helperText: '一行一个，也可用逗号。支持 /正则/。', alignLabelWithHint: true)),
            const SizedBox(height: 12),
            TextField(controller: _secondary, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: '副关键词', alignLabelWithHint: true)),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _logic,
              decoration: const InputDecoration(labelText: '副关键词逻辑'),
              items: const [
                DropdownMenuItem(value: WiLogic.andAny, child: Text('命中任一副关键词')),
                DropdownMenuItem(value: WiLogic.andAll, child: Text('命中全部副关键词')),
                DropdownMenuItem(value: WiLogic.notAny, child: Text('不能命中任何副关键词')),
                DropdownMenuItem(value: WiLogic.notAll, child: Text('不能全部命中')),
              ],
              onChanged: (value) => setState(() => _logic = value ?? WiLogic.andAny),
            ),
            const SizedBox(height: 12),
            TextField(controller: _content, minLines: 8, maxLines: 16, decoration: const InputDecoration(labelText: '内容', alignLabelWithHint: true)),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _position,
              decoration: const InputDecoration(labelText: '插入位置'),
              items: const [
                DropdownMenuItem(value: WiPosition.before, child: Text('角色定义之前')),
                DropdownMenuItem(value: WiPosition.after, child: Text('角色定义之后')),
                DropdownMenuItem(value: WiPosition.anTop, child: Text('作者注上方（并入角色前）')),
                DropdownMenuItem(value: WiPosition.anBottom, child: Text('作者注下方（并入角色后）')),
                DropdownMenuItem(value: WiPosition.atDepth, child: Text('插入到对话深度')),
                DropdownMenuItem(value: WiPosition.emTop, child: Text('示例对话之前')),
                DropdownMenuItem(value: WiPosition.emBottom, child: Text('示例对话之后')),
                DropdownMenuItem(value: WiPosition.outlet, child: Text('出口（并入角色前）')),
              ],
              onChanged: (value) => setState(() => _position = value ?? WiPosition.before),
            ),
            if (_position == WiPosition.atDepth) ...[
              const SizedBox(height: 12),
              TextField(controller: _depth, decoration: const InputDecoration(labelText: '深度', helperText: '0 表示紧挨着最新一条消息之后')),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _role.clamp(0, 2),
                decoration: const InputDecoration(labelText: '插入身份'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('系统')),
                  DropdownMenuItem(value: 1, child: Text('用户')),
                  DropdownMenuItem(value: 2, child: Text('角色')),
                ],
                onChanged: (value) => setState(() => _role = value ?? 0),
              ),
            ],
            const SizedBox(height: 12),
            TextField(controller: _order, decoration: const InputDecoration(labelText: '顺序', helperText: '数字越大越优先占预算，正文里也更靠后')),
            const SizedBox(height: 12),
            TextField(controller: _probability, decoration: const InputDecoration(labelText: '触发概率（0-100）')),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('高级'),
              children: [
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('使用副关键词'), value: _selective, onChanged: (value) => setState(() => _selective = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('递归时不再扫描这条'), value: _excludeRecursion, onChanged: (value) => setState(() => _excludeRecursion = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('命中后不把内容拿去递归'), value: _preventRecursion, onChanged: (value) => setState(() => _preventRecursion = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('只在递归时检查'), value: _delayUntilRecursion, onChanged: (value) => setState(() => _delayUntilRecursion = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('忽略预算'), value: _ignoreBudget, onChanged: (value) => setState(() => _ignoreBudget = value)),
                TextField(controller: _scanDepth, decoration: const InputDecoration(labelText: '单独扫描深度', helperText: '留空则跟随全局设置')),
                const SizedBox(height: 12),
                _triField('整词匹配', _whole, (value) => setState(() => _whole = value)),
                _triField('区分大小写', _case, (value) => setState(() => _case = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描用户人设'), value: _matchPersona, onChanged: (value) => setState(() => _matchPersona = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描角色描述'), value: _matchDescription, onChanged: (value) => setState(() => _matchDescription = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描角色性格'), value: _matchPersonality, onChanged: (value) => setState(() => _matchPersonality = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描深度提示'), value: _matchDepth, onChanged: (value) => setState(() => _matchDepth = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描场景'), value: _matchScenario, onChanged: (value) => setState(() => _matchScenario = value)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('也扫描创作者备注'), value: _matchNotes, onChanged: (value) => setState(() => _matchNotes = value)),
                TextField(controller: _group, decoration: const InputDecoration(labelText: '分组', helperText: '同组只保留一条')),
                const SizedBox(height: 12),
                TextField(controller: _weight, decoration: const InputDecoration(labelText: '组内权重')),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('组内优先，不抽签'), value: _groupOverride, onChanged: (value) => setState(() => _groupOverride = value)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _triField(String label, int value, ValueChanged<int> onChanged) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: const [
        DropdownMenuItem(value: 0, child: Text('跟随全局')),
        DropdownMenuItem(value: 1, child: Text('开')),
        DropdownMenuItem(value: 2, child: Text('关')),
      ],
      onChanged: (next) => onChanged(next ?? 0),
    );
  }

  int _tri(bool? value) => value == null ? 0 : value ? 1 : 2;

  bool? _fromTri(int value) => switch (value) { 1 => true, 2 => false, _ => null };

  WorldEntry _apply() {
    final entry = widget.entry;
    entry.comment = _comment.text;
    entry.keys = splitKeys(_keys.text);
    entry.secondaryKeys = splitKeys(_secondary.text);
    entry.content = _content.text;
    entry.order = int.tryParse(_order.text.trim()) ?? 100;
    entry.depth = int.tryParse(_depth.text.trim()) ?? 4;
    entry.probability = (int.tryParse(_probability.text.trim()) ?? 100).clamp(0, 100);
    entry.useProbability = entry.probability < 100;
    entry.scanDepth = int.tryParse(_scanDepth.text.trim());
    entry.group = _group.text.trim();
    entry.groupWeight = int.tryParse(_weight.text.trim()) ?? 100;
    entry.selectiveLogic = _logic;
    entry.position = _position;
    entry.role = _role;
    entry.matchWholeWords = _fromTri(_whole);
    entry.caseSensitive = _fromTri(_case);
    entry.enabled = _enabled;
    entry.constant = _constant;
    entry.selective = _selective;
    entry.preventRecursion = _preventRecursion;
    entry.excludeRecursion = _excludeRecursion;
    entry.delayUntilRecursion = _delayUntilRecursion ? 1 : 0;
    entry.ignoreBudget = _ignoreBudget;
    entry.groupOverride = _groupOverride;
    entry.matchPersonaDescription = _matchPersona;
    entry.matchCharacterDescription = _matchDescription;
    entry.matchCharacterPersonality = _matchPersonality;
    entry.matchCharacterDepthPrompt = _matchDepth;
    entry.matchScenario = _matchScenario;
    entry.matchCreatorNotes = _matchNotes;
    entry.raw['addMemo'] = entry.comment.trim().isNotEmpty;
    return entry;
  }
}
