import 'package:flutter/material.dart';

import '../state/tavern_scope.dart';
import '../widgets/character_export.dart';
import '../widgets/io.dart';
import 'character_edit_screen.dart';
import 'local_file_screen.dart';
import 'chat_screen.dart';

class CharacterListScreen extends StatefulWidget {
  const CharacterListScreen({super.key});

  @override
  State<CharacterListScreen> createState() => _CharacterListScreenState();
}

class _CharacterListScreenState extends State<CharacterListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final controller = TavernScope.of(context);
    final query = _query.trim().toLowerCase();
    final cards = controller.characters.where((card) {
      if (query.isEmpty) return true;
      final hay = '${card.name}\n${card.tags.join(' ')}\n${card.scenario}'.toLowerCase();
      return hay.contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('角色'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '导入角色卡',
            icon: const Icon(Icons.add),
            onSelected: (kind) => _import(context, kind),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'png', child: Text('导入 PNG')),
              PopupMenuItem(value: 'json', child: Text('导入 JSON')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'character-fab',
        onPressed: () {
          final card = controller.createCharacter();
          _open(context, card.id);
        },
        icon: const Icon(Icons.person_add_alt),
        label: const Text('新建'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: '搜索角色'),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: cards.isEmpty
                ? const _Empty(text: '还没有角色。可以新建，或导入 SillyTavern 的 JSON / PNG 角色卡。')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                    itemCount: cards.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final card = cards[index];
                      final preview = card.scenario.trim().isNotEmpty ? card.scenario : card.description;
                      return Card(
                        child: ListTile(
                          title: Text(card.name.trim().isEmpty ? '未命名角色' : card.name),
                          subtitle: Text(
                            preview.trim().isEmpty ? '还没有描述' : preview.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _open(context, card.id),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) => _menu(context, card.id, value),
                            itemBuilder: (context) => const [
                              PopupMenuItem(value: 'chat', child: Text('开聊')),
                              PopupMenuItem(value: 'edit', child: Text('编辑')),
                              PopupMenuItem(value: 'export-json', child: Text('导出 JSON')),
                              PopupMenuItem(value: 'export-png', child: Text('导出 PNG 角色卡')),
                              PopupMenuItem(value: 'delete', child: Text('删除')),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, String id) {
    final controller = TavernScope.of(context);
    final card = controller.characterById(id);
    if (card == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CharacterEditScreen(controller: controller, card: card)),
    );
  }

  Future<void> _menu(BuildContext context, String id, String action) async {
    final controller = TavernScope.of(context);
    final card = controller.characterById(id);
    if (card == null) return;
    switch (action) {
      case 'edit':
        _open(context, id);
        break;
      case 'chat':
        final chat = await controller.startChat(card);
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChatScreen(controller: controller, chat: chat)),
        );
        break;
      case 'export-json':
        try {
          await exportCharacterJson(context, controller, card);
        } catch (error) {
          if (context.mounted) showNotice(context, '导出失败：$error');
        }
        break;
      case 'export-png':
        try {
          await exportCharacterPng(context, controller, card);
        } catch (error) {
          if (context.mounted) showNotice(context, '导出失败：$error');
        }
        break;
      case 'delete':
        final ok = await confirmDelete(context, '删除「${card.name}」？');
        if (!ok) return;
        await controller.deleteCharacter(id);
    }
  }

  Future<void> _import(BuildContext context, String kind) async {
    try {
      final PickedFile? picked;
      if (kind == 'png') {
        picked = await pickImageFile();
      } else {
        if (!context.mounted) return;
        picked = await pickImportFile(context, allowPng: false);
      }
      if (picked == null || !context.mounted) return;
      final controller = TavernScope.of(context);
      final card = await controller.importCharacterBytes(picked.bytes, fallbackName: picked.stem);
      if (!context.mounted) return;
      final lore = card.embeddedWorldId == null ? '' : '，并带入了内嵌世界书';
      showNotice(context, '已导入 ${card.name}$lore');
    } on FileAccessException catch (error) {
      if (context.mounted) showNotice(context, '$error');
    } catch (error) {
      if (!context.mounted) return;
      showNotice(context, kind == 'png' ? '这张图片里没有角色卡数据' : '导入失败：$error');
    }
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}
