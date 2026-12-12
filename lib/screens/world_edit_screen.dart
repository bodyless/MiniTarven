import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/world_book.dart';
import '../state/tavern_controller.dart';
import '../widgets/io.dart';
import 'entry_edit_screen.dart';

class WorldEditScreen extends StatefulWidget {
  const WorldEditScreen({super.key, required this.controller, required this.book});

  final TavernController controller;
  final WorldBook book;

  @override
  State<WorldEditScreen> createState() => _WorldEditScreenState();
}

class _WorldEditScreenState extends State<WorldEditScreen> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.book.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = [...widget.book.entries]..sort((a, b) {
        final order = a.displayIndex.compareTo(b.displayIndex);
        if (order != 0) return order;
        return a.uid.compareTo(b.uid);
      });
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _close();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('编辑世界书'),
          actions: [
            IconButton(tooltip: '导出', onPressed: _export, icon: const Icon(Icons.file_upload_outlined)),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'world-entry-fab',
          onPressed: _addEntry,
          icon: const Icon(Icons.add),
          label: const Text('条目'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: '世界书名字'),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text('还没有条目。常驻条目会一直进入提示词；带关键词的条目只在最近对话命中时进入。'),
              ),
            for (final entry in entries)
              Card(
                child: ListTile(
                  title: Text(entry.title),
                  subtitle: Text(_subtitle(entry), maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: entry.enabled ? null : const Icon(Icons.visibility_off_outlined),
                  onTap: () => _edit(entry),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _subtitle(WorldEntry entry) {
    final where = switch (entry.position) {
      WiPosition.after => '角色后',
      WiPosition.atDepth => '深度 ${entry.depth}',
      WiPosition.emTop => '示例前',
      WiPosition.emBottom => '示例后',
      _ => '角色前',
    };
    final keys = entry.constant ? '常驻' : (entry.keys.isEmpty ? '无关键词' : entry.keys.take(4).join('、'));
    return '$where · 顺序 ${entry.order} · $keys';
  }

  Future<void> _persist() async {
    widget.book.name = _name.text.trim().isEmpty ? '未命名世界书' : _name.text.trim();
    await widget.controller.saveWorld(widget.book);
  }

  Future<void> _close() async {
    try {
      await _persist();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) showNotice(context, '保存失败：$error');
    }
  }

  Future<void> _export() async {
    try {
      await _persist();
      if (!mounted) return;
      final saved = await saveJsonFile('${safeFileName(widget.book.name)}.json', widget.book.toExport());
      if (mounted && saved) showNotice(context, '已导出');
    } catch (error) {
      if (mounted) showNotice(context, '导出失败：$error');
    }
  }

  Future<void> _addEntry() async {
    final used = widget.book.entries.fold<int>(0, (maxUid, entry) => entry.uid > maxUid ? entry.uid : maxUid);
    final display = widget.book.entries.fold<int>(0, (maxIndex, entry) => entry.displayIndex > maxIndex ? entry.displayIndex : maxIndex);
    final entry = WorldEntry.blank(uid: used + 1, displayIndex: display + 1);
    await _edit(entry);
  }

  Future<void> _edit(WorldEntry entry) async {
    final copy = WorldEntry((jsonDecode(jsonEncode(entry.raw)) as Map).map((key, value) => MapEntry(key.toString(), value)));
    if (!mounted) return;
    final result = await Navigator.push<EntryEditResult>(
      context,
      MaterialPageRoute(builder: (_) => EntryEditScreen(entry: copy)),
    );
    if (result == null) return;
    final entries = widget.book.entries;
    final index = entries.indexWhere((item) => item.uid == entry.uid);
    if (result.deleted) {
      if (index >= 0) entries.removeAt(index);
    } else if (result.entry != null) {
      if (index >= 0) {
        entries[index] = result.entry!;
      } else {
        entries.add(result.entry!);
      }
    }
    if (!mounted) return;
    setState(() {});
    await _persist();
  }
}
