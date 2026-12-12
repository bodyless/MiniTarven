import 'package:flutter/material.dart';

import '../logic/group_chat.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../state/tavern_controller.dart';

/// 选出成员和可选群名。取消时返回 null。
Future<({List<CharacterCard> members, String name})?> showNewGroupDialog(
  BuildContext context,
  List<CharacterCard> characters,
) {
  return showDialog<({List<CharacterCard> members, String name})>(
    context: context,
    builder: (context) => _NewGroupDialog(characters: characters),
  );
}

/// 改成员、顺序和回复策略。点「让 TA 说」时弹出该角色的 id。
Future<String?> showGroupMembersSheet(
  BuildContext context, {
  required TavernController controller,
  required ChatSession session,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _GroupMembersSheet(controller: controller, session: session),
  );
}

class _NewGroupDialog extends StatefulWidget {
  const _NewGroupDialog({required this.characters});

  final List<CharacterCard> characters;

  @override
  State<_NewGroupDialog> createState() => _NewGroupDialogState();
}

class _NewGroupDialogState extends State<_NewGroupDialog> {
  final _name = TextEditingController();
  final _picked = <String>{};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('新群聊'),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(hintText: '群名，可以留空'),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('选成员', style: Theme.of(context).textTheme.titleSmall),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final card in widget.characters)
                    CheckboxListTile(
                      value: _picked.contains(card.id),
                      contentPadding: EdgeInsets.zero,
                      title: Text(_cardName(card)),
                      onChanged: (checked) {
                        setState(() {
                          if (checked == true) {
                            _picked.add(card.id);
                          } else {
                            _picked.remove(card.id);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () {
                  final members = [
                    for (final card in widget.characters)
                      if (_picked.contains(card.id)) card,
                  ];
                  Navigator.pop(context, (members: members, name: _name.text));
                },
          child: const Text('创建'),
        ),
      ],
    );
  }
}

class _GroupMembersSheet extends StatefulWidget {
  const _GroupMembersSheet({required this.controller, required this.session});

  final TavernController controller;
  final ChatSession session;

  @override
  State<_GroupMembersSheet> createState() => _GroupMembersSheetState();
}

class _GroupMembersSheetState extends State<_GroupMembersSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.session.title);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text('群成员', style: Theme.of(context).textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(hintText: '群名'),
                  onChanged: (value) {
                    final next = value.trim();
                    if (next.isNotEmpty) widget.session.title = next;
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: _strategyValue(session.activationStrategy),
                  items: [
                    for (final strategy in const [groupStrategyNatural, groupStrategyList, groupStrategyManual, groupStrategyPooled])
                      DropdownMenuItem(value: strategy, child: Text(groupStrategyLabel(strategy))),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => session.activationStrategy = value);
                  },
                ),
              ),
              SwitchListTile(
                title: const Text('允许自言自语'),
                subtitle: const Text('自然顺序里，上一位可以接着再说'),
                value: session.allowSelfResponses,
                onChanged: (value) => setState(() => session.allowSelfResponses = value),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (var index = 0; index < session.memberIds.length; index++)
                      _memberTile(index),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: OutlinedButton.icon(
                  onPressed: _addMembers,
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('添加成员'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberTile(int index) {
    final session = widget.session;
    final id = session.memberIds[index];
    final card = widget.controller.characterById(id);
    final muted = session.disabledMemberIds.contains(id);
    final name = card == null ? '已删除的角色' : _cardName(card);
    return ListTile(
      enabled: card != null,
      title: Text(muted ? '$name（已静音）' : name),
      subtitle: Wrap(
        spacing: 4,
        children: [
          if (card != null)
            TextButton(
              onPressed: () => Navigator.pop(context, id),
              child: const Text('让 TA 说'),
            ),
          IconButton(
            tooltip: index == 0 ? null : '上移',
            onPressed: index == 0 ? null : () => _move(index, -1),
            icon: const Icon(Icons.arrow_upward),
          ),
          IconButton(
            tooltip: index == session.memberIds.length - 1 ? null : '下移',
            onPressed: index == session.memberIds.length - 1 ? null : () => _move(index, 1),
            icon: const Icon(Icons.arrow_downward),
          ),
          IconButton(
            tooltip: muted ? '取消静音' : '静音',
            onPressed: () => _toggleMute(id),
            icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
          ),
          IconButton(
            tooltip: '移出',
            onPressed: () => _remove(id),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Future<void> _addMembers() async {
    final session = widget.session;
    final available = [
      for (final card in widget.controller.characters)
        if (!session.memberIds.contains(card.id)) card,
    ];
    if (!mounted) return;
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('没有可以再加的角色')));
      return;
    }
    final picked = await showDialog<List<CharacterCard>>(
      context: context,
      builder: (context) => _PickMembersDialog(characters: available),
    );
    if (picked == null || picked.isEmpty) return;
    setState(() {
      for (final card in picked) {
        if (!session.memberIds.contains(card.id)) session.memberIds.add(card.id);
      }
      if (session.characterId.isEmpty) session.characterId = session.memberIds.first;
    });
  }

  void _move(int index, int delta) {
    final members = widget.session.memberIds;
    final next = index + delta;
    if (next < 0 || next >= members.length) return;
    setState(() {
      final id = members.removeAt(index);
      members.insert(next, id);
      if (widget.session.characterId.isEmpty || !members.contains(widget.session.characterId)) {
        widget.session.characterId = members.first;
      }
    });
  }

  void _toggleMute(String id) {
    final disabled = widget.session.disabledMemberIds;
    setState(() {
      if (disabled.contains(id)) {
        disabled.remove(id);
      } else {
        disabled.add(id);
      }
    });
  }

  void _remove(String id) {
    final session = widget.session;
    setState(() {
      session.memberIds.remove(id);
      session.disabledMemberIds.remove(id);
      if (session.characterId == id) {
        session.characterId = session.memberIds.isEmpty ? '' : session.memberIds.first;
      }
    });
  }
}

class _PickMembersDialog extends StatefulWidget {
  const _PickMembersDialog({required this.characters});

  final List<CharacterCard> characters;

  @override
  State<_PickMembersDialog> createState() => _PickMembersDialogState();
}

class _PickMembersDialogState extends State<_PickMembersDialog> {
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加成员'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final card in widget.characters)
              CheckboxListTile(
                value: _picked.contains(card.id),
                contentPadding: EdgeInsets.zero,
                title: Text(_cardName(card)),
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      _picked.add(card.id);
                    } else {
                      _picked.remove(card.id);
                    }
                  });
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () {
                  Navigator.pop(context, [
                    for (final card in widget.characters)
                      if (_picked.contains(card.id)) card,
                  ]);
                },
          child: const Text('添加'),
        ),
      ],
    );
  }
}

int _strategyValue(int strategy) {
  switch (strategy) {
    case groupStrategyList:
    case groupStrategyManual:
    case groupStrategyPooled:
      return strategy;
    default:
      return groupStrategyNatural;
  }
}

String _cardName(CharacterCard card) {
  final name = card.name.trim();
  return name.isEmpty ? '未命名角色' : name;
}
