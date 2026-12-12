import 'package:flutter/material.dart';

import '../logic/tag_visual.dart';
import '../models/tag_visual_rule.dart';
import '../theme/tavern_typography.dart';
import 'io.dart';
import 'tag_visual_text.dart';

/// 设置「显示」页里的标签可视化。改的是规则列表，不碰聊天原文。
class TagVisualSection extends StatelessWidget {
  const TagVisualSection({
    super.key,
    required this.rules,
    required this.onChanged,
    required this.newId,
  });

  final List<TagVisualRule> rules;
  final ValueChanged<List<TagVisualRule>> onChanged;
  final String Function() newId;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('标签可视化', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('改变气泡上显示文本的渲染效果。'),
        const SizedBox(height: 8),
        if (rules.isEmpty) const Text('还没有规则。'),
        for (final rule in rules)
          Card(
            key: ValueKey(rule.id),
            child: ListTile(
              contentPadding: const EdgeInsets.only(left: 16, right: 8),
              leading: _ColorDot(color: rule.color),
              title: Text('<${rule.name}>'),
              subtitle: Text(rule.visible ? '可见' : '气泡里隐藏'),
              trailing: Switch(
                value: rule.visible,
                onChanged: (value) => _toggle(rule, value),
              ),
              onTap: () => _edit(context, rule),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => _edit(context, null),
          icon: const Icon(Icons.add),
          label: const Text('新增规则'),
        ),
      ],
    );
  }

  void _toggle(TagVisualRule rule, bool visible) {
    onChanged([
      for (final item in rules)
        item.id == rule.id ? (item.copy()..visible = visible) : item.copy(),
    ]);
  }

  Future<void> _edit(BuildContext context, TagVisualRule? rule) async {
    final result = await showDialog<_RuleEditResult>(
      context: context,
      builder: (context) =>
          _TagRuleDialog(existing: rule, taken: rules, newId: newId),
    );
    if (result == null) return;
    if (result.deleted) {
      if (!context.mounted || rule == null) return;
      final ok = await confirmDelete(context, '删除标签「${rule.name}」？');
      if (!ok) return;
      onChanged([
        for (final item in rules)
          if (item.id != rule.id) item.copy(),
      ]);
      return;
    }
    final saved = result.rule;
    if (saved == null) return;
    if (rule == null) {
      onChanged([...rules.map((item) => item.copy()), saved]);
      return;
    }
    onChanged([
      for (final item in rules) item.id == rule.id ? saved : item.copy(),
    ]);
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});

  static const _size = 28.0;

  final int color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: Color(color),
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    );
  }
}

class _RuleEditResult {
  const _RuleEditResult.saved(this.rule) : deleted = false;

  const _RuleEditResult.deleted() : rule = null, deleted = true;

  final TagVisualRule? rule;
  final bool deleted;
}

class _TagRuleDialog extends StatefulWidget {
  const _TagRuleDialog({
    required this.existing,
    required this.taken,
    required this.newId,
  });

  final TagVisualRule? existing;
  final List<TagVisualRule> taken;
  final String Function() newId;

  @override
  State<_TagRuleDialog> createState() => _TagRuleDialogState();
}

class _TagRuleDialogState extends State<_TagRuleDialog> {
  /// 对话框左右留白加上内容区内边距，用来算出调色盘的可用宽度。
  static const _dialogChrome = 128.0;
  static const _maxDialogWidth = 420.0;
  static const _swatchSize = 36.0;
  static const _previewLead = '（看着她的眼睛）';
  static const _previewLine = '你怎么了？';
  static const _previewTag = 'talk';

  late final TextEditingController _name;
  late int _color;
  late bool _visible;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.name ?? '');
    _color = existing?.color ?? TagVisualRule.defaultColor;
    _visible = existing?.visible ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final contentWidth = (MediaQuery.sizeOf(context).width - _dialogChrome)
        .clamp(0.0, _maxDialogWidth);
    return AlertDialog(
      title: Text(existing == null ? '新增规则' : '编辑规则'),
      content: SizedBox(
        width: contentWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                autofocus: existing == null,
                decoration: InputDecoration(
                  labelText: '标签名',
                  hintText: 'talk',
                  helperText: '只写名字，不用尖括号',
                  errorText: _error,
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('是否可见'),
                subtitle: const Text('关闭后，气泡里不显示这对标签和里面的字。'),
                value: _visible,
                onChanged: (value) => setState(() => _visible = value),
              ),
              Text('颜色', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in TagVisualRule.palette)
                    _Swatch(
                      color: color,
                      selected: color == _color,
                      size: _swatchSize,
                      onTap: () => setState(() => _color = color),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('预览', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: _preview(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (existing != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _RuleEditResult.deleted()),
            child: const Text('删除'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }

  Widget _preview() {
    final name = _name.text.trim();
    if (!isValidTagName(name)) {
      final shown = name.isEmpty ? _previewTag : name;
      return Text('$_previewLead<$shown>$_previewLine</$shown>');
    }
    final source = '$_previewLead<$name>$_previewLine</$name>';
    final rules = [
      TagVisualRule(
        id: 'preview',
        name: name,
        color: _color,
        visible: _visible,
      ),
    ];
    if (renderTagVisual(source, rules).isEmpty) return const Text('气泡里不会出现这段字');
    return TagVisualText(
      text: source,
      rules: rules,
      style: TavernTextStyles.of(context).bubble,
    );
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '先写标签名');
      return;
    }
    if (name.length > TagVisualRule.maxNameLength) {
      setState(() => _error = '标签名最多 ${TagVisualRule.maxNameLength} 个字');
      return;
    }
    if (!isValidTagName(name)) {
      setState(() => _error = '用文字开头，后面可以接数字、下划线或连字符');
      return;
    }
    if (tagNameTaken(widget.taken, name, exceptId: widget.existing?.id)) {
      setState(() => _error = '已经有名为 $name 的规则');
      return;
    }
    Navigator.pop(
      context,
      _RuleEditResult.saved(
        TagVisualRule(
          id: widget.existing?.id ?? widget.newId(),
          name: name,
          color: _color,
          visible: _visible,
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.size,
    required this.onTap,
  });

  final int color;
  final bool selected;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '颜色 ${color.toRadixString(16).padLeft(8, '0')}',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Color(color),
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.onSurface : scheme.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
        ),
      ),
    );
  }
}
