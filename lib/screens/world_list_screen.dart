import 'package:flutter/material.dart';

import '../state/tavern_scope.dart';
import '../widgets/io.dart';
import 'local_file_screen.dart';
import 'world_edit_screen.dart';

class WorldListScreen extends StatelessWidget {
  const WorldListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = TavernScope.of(context);
    final books = controller.worlds;
    return Scaffold(
      appBar: AppBar(
        title: const Text('世界书'),
        actions: [
          IconButton(
            tooltip: '导入世界书',
            onPressed: () => _import(context),
            icon: const Icon(Icons.file_download_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'world-fab',
        onPressed: () {
          final book = controller.createWorld();
          _open(context, book.id);
        },
        icon: const Icon(Icons.add),
        label: const Text('新建'),
      ),
      body: books.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  '还没有世界书。可以新建，或导入 SillyTavern 的世界书 JSON。',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
              itemCount: books.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final book = books[index];
                final enabled = book.entries.where((entry) => entry.enabled).length;
                return Card(
                  child: ListTile(
                    title: Text(book.name),
                    subtitle: Text('$enabled / ${book.entries.length} 条启用'),
                    onTap: () => _open(context, book.id),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) => _menu(context, book.id, value),
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'export', child: Text('导出 JSON')),
                        PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  void _open(BuildContext context, String id) {
    final controller = TavernScope.of(context);
    final book = controller.worldById(id);
    if (book == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WorldEditScreen(controller: controller, book: book)),
    );
  }

  Future<void> _menu(BuildContext context, String id, String action) async {
    final controller = TavernScope.of(context);
    final book = controller.worldById(id);
    if (book == null) return;
    switch (action) {
      case 'edit':
        _open(context, id);
        break;
      case 'export':
        final saved = await saveJsonFile('${safeFileName(book.name)}.json', book.toExport());
        if (context.mounted && saved) showNotice(context, '已导出 ${book.name}');
        break;
      case 'delete':
        final ok = await confirmDelete(context, '删除「${book.name}」？');
        if (!ok) return;
        await controller.deleteWorld(id);
    }
  }

  Future<void> _import(BuildContext context) async {
    try {
      final picked = await pickImportFile(context, allowPng: false);
      if (picked == null || !context.mounted) return;
      final book = await TavernScope.of(context).importWorldBytes(picked.bytes, fallbackName: picked.stem);
      if (!context.mounted) return;
      showNotice(context, '已导入 ${book.name}，${book.entries.length} 条');
    } catch (error) {
      if (!context.mounted) return;
      showNotice(context, '导入失败：$error');
    }
  }
}
