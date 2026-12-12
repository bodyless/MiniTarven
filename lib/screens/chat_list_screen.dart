import 'package:flutter/material.dart';

import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../state/tavern_scope.dart';
import '../widgets/group_members_sheet.dart';
import '../widgets/io.dart';
import 'chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  /// 两个扩展按钮叠在右下角，列表底下要留出它们的高度。
  static const _listBottomInset = 156.0;
  static const _fabGap = 12.0;

  @override
  Widget build(BuildContext context) {
    final controller = TavernScope.of(context);
    final chats = controller.chats;
    return Scaffold(
      appBar: AppBar(title: const Text('聊天')),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'group-fab',
            onPressed: () => _newGroup(context),
            icon: const Icon(Icons.groups_outlined),
            label: const Text('新群聊'),
          ),
          const SizedBox(height: _fabGap),
          FloatingActionButton.extended(
            heroTag: 'chat-fab',
            onPressed: () => _newChat(context),
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('新聊天'),
          ),
        ],
      ),
      body: chats.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text('还没有聊天。选一个角色，直接和远端模型开始。', textAlign: TextAlign.center),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, _listBottomInset),
              itemCount: chats.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final chat = chats[index];
                final character = controller.characterById(chat.characterId);
                final preview = chat.messages.isEmpty ? '还没有消息' : chat.messages.last.content;
                final title = chat.isGroup ? chat.title : (character?.name ?? chat.title);
                return Dismissible(
                  key: ValueKey(chat.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: Theme.of(context).colorScheme.error,
                    child: const Icon(Icons.delete_outline),
                  ),
                  confirmDismiss: (_) => confirmDelete(context, '删除这次聊天？'),
                  onDismissed: (_) => controller.deleteChat(chat.id),
                    child: Card(
                    child: ListTile(
                      leading: chat.isGroup ? const Icon(Icons.groups_outlined) : null,
                      title: Text(title),
                      subtitle: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: Text(_stamp(chat.updatedAt), style: Theme.of(context).textTheme.labelSmall),
                      onTap: () => _open(context, chat),
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _stamp(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day} $hour:$minute';
  }

  void _open(BuildContext context, ChatSession chat) {
    final controller = TavernScope.of(context);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatScreen(controller: controller, chat: chat)),
    );
  }

  Future<void> _newChat(BuildContext context) async {
    final controller = TavernScope.of(context);
    if (controller.characters.isEmpty) {
      showNotice(context, '先创建一个角色');
      return;
    }
    final card = await showDialog<CharacterCard>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选一个角色'),
        children: [
          for (final card in controller.characters)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, card),
              child: Text(card.name.trim().isEmpty ? '未命名角色' : card.name),
            ),
        ],
      ),
    );
    if (card == null || !context.mounted) return;
    final chat = await controller.startChat(card);
    if (!context.mounted) return;
    _open(context, chat);
  }

  Future<void> _newGroup(BuildContext context) async {
    final controller = TavernScope.of(context);
    if (controller.characters.isEmpty) {
      showNotice(context, '先创建一个角色');
      return;
    }
    final picked = await showNewGroupDialog(context, controller.characters);
    if (picked == null || !context.mounted) return;
    final chat = await controller.startGroupChat(picked.members, name: picked.name);
    if (!context.mounted) return;
    _open(context, chat);
  }
}
