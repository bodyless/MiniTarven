import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/chat_send.dart';
import '../logic/group_chat.dart';
import '../logic/prompt_builder.dart';
import '../logic/tag_visual.dart';
import '../models/avatar_crop.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/sampler_preset.dart';
import '../models/tag_visual_rule.dart';
import '../platform/host.dart';
import '../plugins/plugin_registry.dart';
import '../services/llm_client.dart';
import '../services/speech.dart';
import '../state/tavern_controller.dart';
import '../widgets/avatar_region.dart';
import '../widgets/group_members_sheet.dart';
import '../widgets/io.dart';
import '../theme/tavern_typography.dart';
import '../widgets/tag_visual_text.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.controller, required this.chat});

  final TavernController controller;
  final ChatSession chat;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  /// 描边输入框默认内边距是左 12、上 20、右 12、下 12。聊天框收成一半。
  static const _composerPadding = EdgeInsets.fromLTRB(6, 10, 6, 6);

  /// 单行列表默认高 56，标题约 24，上下各空 16。世界书条把这段空隙收成一半。
  static const _loreBarHeight = 40.0;

  /// Material 3 的图标按钮最小是 40，图标 24。只改 fixedSize 压不住这个最小值，两个并排时图标之间仍会空出一截。
  static const _composerIconSize = 18.0;

  /// 气泡头像直径。输入框上方的点选头像再大一圈，方便点。
  static const _bubbleAvatarSize = 28.0;
  static const _speakerAvatarSize = 36.0;
  static const _speakerStripGap = 8.0;
  static const _speakerStripVerticalInset = 4.0;

  /// 头像条和输入框之间的空隙。条内上下各还有 [_speakerStripVerticalInset]。
  static const _speakerFieldGap = 12.0;
  static const _mutedSpeakerOpacity = 0.4;
  static const _composerButtonSize = Size(28, 40);
  static const _inspireSpinnerStroke = 2.0;

  static const _composerButtonStyle = ButtonStyle(
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: WidgetStatePropertyAll(EdgeInsets.zero),
    minimumSize: WidgetStatePropertyAll(_composerButtonSize),
    maximumSize: WidgetStatePropertyAll(_composerButtonSize),
    fixedSize: WidgetStatePropertyAll(_composerButtonSize),
    iconSize: WidgetStatePropertyAll(_composerIconSize),
  );

  final _input = TextEditingController();
  final _llm = LlmClient();
  final _speech = Speech();
  final _prompt = const PromptBuilder();
  late final ChatSession _session;
  LlmGeneration? _generation;
  var _busy = false;
  var _inspiring = false;
  var _hideHint = false;
  var _draftEmpty = true;
  var _haltGroup = false;

  @override
  void initState() {
    super.initState();
    _session = widget.chat;
    widget.controller.addListener(_onLibraryChanged);
    _input.addListener(_onDraft);
    _speech.onIdle = () {
      if (mounted) setState(() {});
    };
    _speech.prepare();
  }

  void _onLibraryChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onLibraryChanged);
    _generation?.cancel();
    _speech.stop();
    _input.removeListener(_onDraft);
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 聊天是 Navigator.push 出来的新路由，不在首页的 TavernScope 下面。
    final settings = widget.controller.settings;
    final character = widget.controller.characterById(_session.characterId);
    final ready = settings.apiBaseUrl.trim().isNotEmpty && settings.model.trim().isNotEmpty;
    final composerPlugins = [
      for (final plugin in installedPlugins)
        if (plugin.showsComposerButton(settings)) plugin,
    ];
    final userName = _displayName(settings.userName, _session.userName, '你');
    final titleText = _session.isGroup
        ? _displayName(_session.title, '', '群聊')
        : _displayName(character?.name ?? '', _session.title, '角色');
    final backdrop = _session.isGroup && _session.memberIds.length > 1 ? null : character;
    final portrait = backdrop == null ? null : widget.controller.repo.characterPortrait(backdrop.id);
    final charAvatar = portrait != null && portrait.existsSync() ? FileImage(portrait) : null;
    final background = charAvatar;
    return Scaffold(
      backgroundColor: background == null ? null : Colors.transparent,
      appBar: AppBar(
        title: Text(titleText),
        actions: [
          if (_session.isGroup)
            IconButton(tooltip: '群成员', onPressed: _busy ? null : _editGroup, icon: const Icon(Icons.groups_outlined)),
          IconButton(tooltip: '查看提示词', onPressed: _busy ? null : _previewPrompt, icon: const Icon(Icons.article_outlined)),
          PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'retry', child: Text('重写上一句')),
              const PopupMenuItem(value: 'continue', child: Text('继续写')),
              if (!_session.isGroup) const PopupMenuItem(value: 'group', child: Text('转换为群聊')),
              const PopupMenuItem(value: 'delete', child: Text('删除聊天')),
            ],
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (background != null) ...[
            Image(image: background, fit: BoxFit.cover, alignment: Alignment.center),
            const ColoredBox(color: Color(0x99120E0B)),
          ],
          Column(
            children: [
          if (!ready && !_hideHint)
            MaterialBanner(
              content: Text(missingApiBanner(currentHost())),
              actions: [
                TextButton(onPressed: () => setState(() => _hideHint = true), child: const Text('知道了')),
              ],
            ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_session.lastActivated.isNotEmpty)
            ExpansionTile(
              dense: true,
              minTileHeight: _loreBarHeight,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text('本次世界书 ${_session.lastActivated.length} 条'),
              children: [
                for (final label in _session.lastActivated)
                  ListTile(dense: true, title: Text(label)),
              ],
            ),
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              itemCount: _session.messages.length,
              itemBuilder: (context, index) {
                final message = _session.messages[_session.messages.length - 1 - index];
                final speaker = message.isUser ? null : _speakerCard(message);
                final speakerName = message.isUser ? userName : _speakerLabel(message, speaker);
                final speakerPortrait = speaker == null ? null : widget.controller.repo.characterPortrait(speaker.id);
                final speakerAvatar = speakerPortrait != null && speakerPortrait.existsSync() ? FileImage(speakerPortrait) : null;
                return _Bubble(
                  message: message,
                  speakerName: speakerName,
                  avatar: message.isUser ? null : speakerAvatar,
                  avatarCrop: message.isUser ? null : speaker?.avatarCrop,
                  showReasoning: settings.showReasoning,
                  tagRules: settings.tagVisualRules,
                  onSwipe: _busy ? null : (delta) => _swipe(message, delta),
                  onLongPress: () => _messageMenu(message),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_session.isGroup && _session.memberIds.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: _speakerFieldGap),
                    child: SizedBox(
                      height: _speakerAvatarSize + _speakerStripVerticalInset * 2,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _session.memberIds.length,
                        separatorBuilder: (context, index) => const SizedBox(width: _speakerStripGap),
                        itemBuilder: (context, index) => Center(child: _speakerButton(_session.memberIds[index])),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 6,
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            hintText: _session.isGroup ? '写给大家…' : '写给角色…',
                            contentPadding: _composerPadding,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _busy ? '停止' : (_draftEmpty ? '继续写' : '发送'),
                        onPressed: _busy ? _stop : _send,
                        style: _composerButtonStyle,
                        icon: Icon(_busy ? Icons.stop_circle : Icons.send, size: _composerIconSize),
                      ),
                      for (final plugin in composerPlugins)
                        IconButton(
                          tooltip: plugin.composerTooltip,
                          onPressed: (_busy || _inspiring) ? null : () => _inspire(plugin),
                          style: _composerButtonStyle,
                          icon: _inspiring
                              ? const SizedBox(
                                  width: _composerIconSize,
                                  height: _composerIconSize,
                                  child: CircularProgressIndicator(strokeWidth: _inspireSpinnerStroke),
                                )
                              : Icon(plugin.composerIcon, size: _composerIconSize),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _menu(String action) async {
    switch (action) {
      case 'retry':
        await _generate(regenerate: true);
        break;
      case 'continue':
        await _generate(continueReply: true);
        break;
      case 'group':
        await _convertToGroup();
        break;
      case 'delete':
        final ok = await confirmDelete(context, '删除这次聊天？');
        if (!ok || !mounted) return;
        await widget.controller.deleteChat(_session.id);
        if (mounted) Navigator.pop(context);
    }
  }

  void _onDraft() {
    final empty = _input.text.trim().isEmpty;
    if (empty == _draftEmpty || !mounted) return;
    setState(() => _draftEmpty = empty);
  }

  Future<void> _send() async {
    if (_busy) return;
    final draft = _input.text;
    if (!paperPlaneSendsDraft(draft)) {
      await _generate(continueReply: true);
      return;
    }
    final text = draft.trim();
    _input.clear();
    _session.messages.add(ChatMessage.user(widget.controller.newId(), text));
    setState(() {});
    await widget.controller.saveChat(_session);
    if (!mounted) return;
    await _generate();
  }

  void _stop() {
    _haltGroup = true;
    _generation?.cancel();
  }

  void _bindGeneration(LlmGeneration? generation) {
    _generation = generation;
    if (mounted) setState(() => _busy = generation != null);
  }

  /// 灯泡走插件自己的请求。默认把选中的句子放进输入框；插件要求立即发送时再走纸飞机。
  Future<void> _inspire(TavernPlugin plugin) async {
    if (_busy || _inspiring) return;
    final settings = widget.controller.settings;
    if (settings.apiBaseUrl.trim().isEmpty || settings.model.trim().isEmpty) {
      showNotice(context, '先在设置里填写接口地址和模型名');
      return;
    }
    final character = _focusCharacter();
    if (character == null) {
      showNotice(context, '这个聊天的角色已经不在了');
      return;
    }
    setState(() => _inspiring = true);
    ComposerPick? picked;
    try {
      picked = await plugin.runComposer(
        context,
        PluginChatContext(
          settings: settings,
          character: character,
          worlds: widget.controller.worlds,
          history: _session.messages,
          draft: _input.text,
          prompts: _prompt,
          llm: _llm,
          bindGeneration: _bindGeneration,
          notify: (message) {
            if (mounted) showNotice(context, message);
          },
          isMounted: () => mounted,
          group: _session.isGroup ? _groupPrompt() : null,
        ),
      );
    } catch (error) {
      if (mounted) showNotice(context, '$error');
    } finally {
      if (mounted) setState(() => _inspiring = false);
    }
    if (!mounted || picked == null || picked.text.trim().isEmpty) return;
    _input.text = picked.text;
    if (picked.sendImmediately) {
      await _send();
      return;
    }
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
  }

  Future<void> _generate({bool regenerate = false, bool continueReply = false, String? forceSpeakerId}) async {
    if (_busy) return;
    final settings = widget.controller.settings;
    if (settings.apiBaseUrl.trim().isEmpty || settings.model.trim().isEmpty) {
      showNotice(context, '先在设置里填写接口地址和模型名');
      return;
    }
    if (_session.isGroup) {
      await _generateGroup(regenerate: regenerate, continueReply: continueReply, forceSpeakerId: forceSpeakerId);
      return;
    }
    final character = widget.controller.characterById(_session.characterId);
    if (character == null) {
      showNotice(context, '这个聊天的角色已经不在了');
      return;
    }
    if (regenerate && !continueAppendsToLastMessage(_session.messages)) {
      showNotice(context, '还没有可以重写的回复');
      return;
    }
    await _generateFor(
      character: character,
      regenerate: regenerate,
      continueReply: continueReply,
      group: null,
      releaseBusy: true,
    );
  }

  Future<void> _generateGroup({
    required bool regenerate,
    required bool continueReply,
    String? forceSpeakerId,
  }) async {
    if (regenerate && !continueAppendsToLastMessage(_session.messages)) {
      showNotice(context, '还没有可以重写的回复');
      return;
    }
    final speakers = _speakerQueue(regenerate: regenerate, continueReply: continueReply, forceSpeakerId: forceSpeakerId);
    if (speakers.isEmpty) {
      showNotice(
        context,
        forceSpeakerId == null && !regenerate && !continueReply ? '这一轮没有人接话。打开成员，点「让 TA 说」。' : '还没有可以开口的成员',
      );
      return;
    }
    _haltGroup = false;
    if (mounted) setState(() => _busy = true);
    try {
      var rewrite = regenerate;
      var extend = continueReply;
      for (final id in speakers) {
        if (_haltGroup || !mounted) return;
        final card = widget.controller.characterById(id);
        if (card == null) continue;
        await _generateFor(
          character: card,
          regenerate: rewrite,
          continueReply: extend,
          group: _groupPrompt(),
          releaseBusy: false,
        );
        rewrite = false;
        extend = false;
      }
    } finally {
      _haltGroup = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateFor({
    required CharacterCard character,
    required bool regenerate,
    required bool continueReply,
    required GroupPrompt? group,
    required bool releaseBusy,
  }) async {
    final settings = widget.controller.settings;
    final history = regenerate
        ? _session.messages.sublist(0, _session.messages.length - 1)
        : List<ChatMessage>.of(_session.messages);
    final prompt = _prompt.build(
      settings: settings,
      character: character,
      worlds: widget.controller.worlds,
      history: history,
      continueReply: continueReply,
      group: group,
    );
    _session.lastActivated = prompt.activated;

    // 上一条是对方的话才接在后面。删掉对方最新一句后，新开一条对方回复。
    final append = continueReply && continueAppendsToLastMessage(_session.messages);
    final ChatMessage message;
    final base = append ? _session.messages.last.content : '';
    if (regenerate || append) {
      message = _session.messages.last;
    } else {
      message = ChatMessage.assistant(widget.controller.newId(), '');
      _session.messages.add(message);
    }
    if (group != null) {
      message.speakerId = character.id;
      message.name = _displayName(character.name, '', '角色');
    }

    setState(() => _busy = true);
    final generation = _llm.generate(settings: settings, turns: prompt.turns);
    final buffer = StringBuffer();
    final reasoning = StringBuffer();
    var stopped = false;
    void stop() {
      stopped = true;
      generation.cancel();
    }

    _generation = LlmGeneration(generation.stream, stop);

    try {
      await for (final delta in generation.stream) {
        if (!mounted) return;
        buffer.write(delta.text);
        reasoning.write(delta.reasoning);
        setState(() {
          message.reasoning = reasoning.toString();
          message.content = append ? '$base${buffer.toString()}' : buffer.toString();
        });
      }
      _commit(message, continueReply: append, base: base, generated: buffer.toString());
    } catch (error) {
      if (buffer.isNotEmpty) {
        _commit(message, continueReply: append, base: base, generated: buffer.toString());
      }
      if (!stopped && mounted) showNotice(context, '$error');
    } finally {
      if (!append && message.content.trim().isEmpty) {
        if (!regenerate) {
          _session.messages.remove(message);
        } else if (message.swipes.any((swipe) => swipe.trim().isNotEmpty)) {
          message.showSwipe(message.swipeIndex.clamp(0, message.swipes.length - 1));
        }
      }
      _generation = null;
      if (releaseBusy && mounted) setState(() => _busy = false);
      await widget.controller.saveChat(_session);
    }
  }

  List<String> _speakerQueue({
    required bool regenerate,
    required bool continueReply,
    String? forceSpeakerId,
  }) {
    if (forceSpeakerId != null) {
      return _session.memberIds.contains(forceSpeakerId) ? [forceSpeakerId] : const [];
    }
    if (regenerate || continueReply) {
      final id = swipeSpeakerId(_session.messages, _session.memberIds);
      return id == null ? const [] : [id];
    }
    final members = _candidates();
    if (members.isEmpty) return const [];
    final input = _session.messages.isNotEmpty && _session.messages.last.isUser ? _session.messages.last.content : '';
    return activateGroupMembers(
      members: members,
      strategy: _session.activationStrategy,
      input: input,
      allowSelfResponses: _session.allowSelfResponses,
      isUserInput: true,
      messages: _session.messages,
    );
  }

  List<GroupCandidate> _candidates() {
    final members = <GroupCandidate>[];
    for (final id in _session.memberIds) {
      if (_session.disabledMemberIds.contains(id)) continue;
      final card = widget.controller.characterById(id);
      if (card == null) continue;
      members.add(GroupCandidate(
        id: id,
        name: _displayName(card.name, '', '未命名角色'),
        talkativeness: card.talkativeness,
      ));
    }
    return members;
  }

  GroupPrompt _groupPrompt() {
    final preset = widget.controller.settings.activePreset;
    final names = <String>[];
    final unmuted = <String>[];
    for (final id in _session.memberIds) {
      final card = widget.controller.characterById(id);
      if (card == null) continue;
      final name = _displayName(card.name, '', '未命名角色');
      names.add(name);
      if (!_session.disabledMemberIds.contains(id)) unmuted.add(name);
    }
    return GroupPrompt(
      memberNames: names,
      unmutedNames: unmuted,
      nudge: preset?.groupNudgePrompt ?? SamplerPreset.defaultGroupNudgePrompt,
      opener: preset?.newGroupChatPrompt ?? SamplerPreset.defaultNewGroupChatPrompt,
    );
  }

  CharacterCard? _focusCharacter() {
    if (!_session.isGroup) return widget.controller.characterById(_session.characterId);
    for (final message in _session.messages.reversed) {
      if (message.isUser || message.speakerId.trim().isEmpty) continue;
      final card = widget.controller.characterById(message.speakerId);
      if (card != null) return card;
    }
    for (final id in _session.memberIds) {
      if (_session.disabledMemberIds.contains(id)) continue;
      final card = widget.controller.characterById(id);
      if (card != null) return card;
    }
    return widget.controller.characterById(_session.characterId);
  }

  CharacterCard? _speakerCard(ChatMessage message) {
    final id = message.speakerId.trim().isNotEmpty ? message.speakerId : (_session.isGroup ? '' : _session.characterId);
    if (id.isEmpty) return null;
    return widget.controller.characterById(id);
  }

  String _speakerLabel(ChatMessage message, CharacterCard? card) {
    if (message.name.trim().isNotEmpty) return message.name.trim();
    return _displayName(card?.name ?? '', _session.isGroup ? '' : _session.title, '角色');
  }

  /// 输入框上方的头像。点和成员表里的「让 TA 说」一样，有草稿就先发出去。
  Widget _speakerButton(String id) {
    final card = widget.controller.characterById(id);
    final muted = _session.disabledMemberIds.contains(id);
    final name = card == null ? '已删除的角色' : _displayName(card.name, '', '未命名角色');
    final portrait = card == null ? null : widget.controller.repo.characterPortrait(card.id);
    final avatar = portrait != null && portrait.existsSync() ? FileImage(portrait) : null;
    return Tooltip(
      message: muted ? '$name（已静音）' : name,
      child: Opacity(
        opacity: card == null || muted ? _mutedSpeakerOpacity : 1,
        child: InkWell(
          onTap: (_busy || card == null) ? null : () => _speakAs(id),
          customBorder: const CircleBorder(),
          child: _Face(
            name: name,
            image: avatar,
            crop: card?.avatarCrop,
            mine: false,
            size: _speakerAvatarSize,
          ),
        ),
      ),
    );
  }

  Future<void> _convertToGroup() async {
    if (_session.isGroup || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('转换为群聊'),
        content: const Text('确定要把这次聊天转成群聊吗？转完不能再变回一对一。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('转换')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await widget.controller.convertChatToGroup(_session);
    if (!mounted) return;
    setState(() {});
    await _editGroup();
  }

  Future<void> _editGroup() async {
    final speakerId = await showGroupMembersSheet(
      context,
      controller: widget.controller,
      session: _session,
    );
    if (!mounted) return;
    await widget.controller.saveChat(_session);
    if (!mounted) return;
    setState(() {});
    if (speakerId == null) return;
    await _speakAs(speakerId);
  }

  Future<void> _speakAs(String id) async {
    if (_busy) return;
    if (paperPlaneSendsDraft(_input.text)) {
      final text = _input.text.trim();
      _input.clear();
      _session.messages.add(ChatMessage.user(widget.controller.newId(), text));
      setState(() {});
      await widget.controller.saveChat(_session);
      if (!mounted) return;
    }
    await _generate(forceSpeakerId: id);
  }

  void _commit(
    ChatMessage message, {
    required bool continueReply,
    required String base,
    required String generated,
  }) {
    final text = continueReply ? '$base$generated' : generated;
    if (text.trim().isEmpty) return;
    message.content = text;
    if (continueReply) {
      if (message.swipes.isEmpty) {
        message.swipes = [text];
        message.swipeIndex = 0;
      } else {
        final index = message.swipeIndex.clamp(0, message.swipes.length - 1);
        message.swipes[index] = text;
        message.swipeIndex = index;
      }
      return;
    }
    if (message.swipes.length == 1 && message.swipes.single.isEmpty) {
      message.swipes = [text];
      message.swipeIndex = 0;
      return;
    }
    message.swipes.add(text);
    message.swipeIndex = message.swipes.length - 1;
  }

  void _swipe(ChatMessage message, int delta) {
    if (message.swipes.length < 2) return;
    message.showSwipe(message.swipeIndex + delta);
    setState(() {});
    widget.controller.saveChat(_session);
  }

  Future<void> _previewPrompt() async {
    final character = _focusCharacter();
    if (character == null) return;
    final settings = widget.controller.settings;
    final prompt = _prompt.build(
      settings: settings,
      character: character,
      worlds: widget.controller.worlds,
      history: _session.messages,
      group: _session.isGroup ? _groupPrompt() : null,
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return FractionallySizedBox(
          heightFactor: 0.9,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(settings.activePreset == null ? '当前上下文' : '当前预设：${settings.activePreset!.name}'),
              if (_session.isGroup) Text('按 ${_displayName(character.name, '', '角色')} 的角色卡预览'),
              Text('约 ${prompt.characters} 字'),
              if (prompt.activated.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('触发：${prompt.activated.join('、')}'),
              ],
              const Divider(),
              for (final turn in prompt.turns) ...[
                Text(turn.label.isEmpty ? turn.role : turn.label, style: Theme.of(context).textTheme.titleSmall),
                Text(turn.role, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 4),
                SelectableText(turn.content),
                const Divider(),
              ],
              if (prompt.withheld.isNotEmpty) ...[
                Text('预设里有，但这次没有发给模型', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                for (final turn in prompt.withheld) ...[
                  Text(turn.label, style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  SelectableText(turn.content),
                  const Divider(),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _messageMenu(ChatMessage message) async {
    final speaking = _speech.speakingId == message.id;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!message.isUser) ListTile(title: const Text('重新生成'), onTap: () => Navigator.pop(context, 'retry')),
            ListTile(title: Text(speaking ? '停止朗读' : '朗读'), onTap: () => Navigator.pop(context, 'speak')),
            ListTile(title: const Text('复制'), onTap: () => Navigator.pop(context, 'copy')),
            ListTile(title: const Text('编辑'), onTap: () => Navigator.pop(context, 'edit')),
            ListTile(title: const Text('删除'), onTap: () => Navigator.pop(context, 'delete')),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'retry':
        await _regenerateMessage(message);
        break;
      case 'speak':
        await _speak(message);
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.content));
        if (mounted) showNotice(context, '已复制');
        break;
      case 'edit':
        final next = await showDialog<String>(
          context: context,
          builder: (context) => _EditMessageDialog(message.content),
        );
        if (next == null) return;
        message.content = next;
        if (message.swipes.isEmpty) {
          message.swipes = [next];
        } else {
          final index = message.swipeIndex.clamp(0, message.swipes.length - 1);
          message.swipes[index] = next;
        }
        setState(() {});
        await widget.controller.saveChat(_session);
        break;
      case 'delete':
        if (_busy) _generation?.cancel();
        _session.messages.remove(message);
        setState(() {});
        await widget.controller.saveChat(_session);
    }
  }

  Future<void> _regenerateMessage(ChatMessage message) async {
    if (message.isUser || _busy) return;
    final index = _session.messages.indexOf(message);
    if (index < 0) return;
    if (index < _session.messages.length - 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('重写这一句？'),
          content: const Text('它后面的消息会被删掉。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('重写')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      _session.messages.removeRange(index + 1, _session.messages.length);
    }
    await _generate(regenerate: true);
  }

  Future<void> _speak(ChatMessage message) async {
    final text = spokenTagText(message.content, widget.controller.settings.tagVisualRules);
    if (text.isEmpty) {
      showNotice(context, '没有可以朗读的内容');
      return;
    }
    try {
      await _speech.toggle(message.id, text);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) showNotice(context, '朗读失败：$error');
    }
  }
}

String _displayName(String primary, String fallback, String empty) {
  final first = primary.trim();
  if (first.isNotEmpty) return first;
  final second = fallback.trim();
  if (second.isNotEmpty) return second;
  return empty;
}

String _initial(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed.characters.first;
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.speakerName,
    required this.avatar,
    required this.avatarCrop,
    required this.showReasoning,
    required this.tagRules,
    required this.onSwipe,
    required this.onLongPress,
  });

  final ChatMessage message;
  final String speakerName;
  final ImageProvider? avatar;
  final AvatarCrop? avatarCrop;
  final bool showReasoning;
  final List<TagVisualRule> tagRules;
  final void Function(int delta)? onSwipe;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final mine = message.isUser;
    final scheme = Theme.of(context).colorScheme;
    final bubbleText = TavernTextStyles.of(context).bubble;
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      onSecondaryTap: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showReasoning && message.reasoning.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  message.reasoning.trim(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            // 气泡按标签规则显示；message.content 仍是带标签的原文。
            message.content.isEmpty
                ? Text('…', style: bubbleText)
                : TagVisualText(text: message.content, rules: tagRules, style: bubbleText),
            if (!mine && message.swipes.length > 1)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: onSwipe == null || message.swipeIndex <= 0 ? null : () => onSwipe!(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${message.swipeIndex + 1}/${message.swipes.length}'),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: onSwipe == null || message.swipeIndex >= message.swipes.length - 1 ? null : () => onSwipe!(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
    final name = Text(
      speakerName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
    );
    final face = _Face(
      name: speakerName,
      image: avatar,
      crop: avatarCrop,
      mine: mine,
      size: _ChatScreenState._bubbleAvatarSize,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: mine
                    ? [
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: name),
                        const SizedBox(width: 6),
                        face,
                      ]
                    : [
                        face,
                        const SizedBox(width: 6),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: name),
                      ],
              ),
            ),
            bubble,
          ],
        ),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.name, required this.image, required this.crop, required this.mine, required this.size});

  final String name;
  final ImageProvider? image;
  final AvatarCrop? crop;
  final bool mine;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final letter = CircleAvatar(
      radius: size / 2,
      backgroundColor: mine ? scheme.primaryContainer : scheme.secondaryContainer,
      foregroundColor: scheme.onSurface,
      child: Text(_initial(name), style: Theme.of(context).textTheme.labelMedium),
    );
    final picture = image;
    if (picture == null) return letter;
    return _HeadCrop(image: picture, size: size, crop: crop, fallback: letter);
  }
}

/// The card file is one picture. The chat background uses all of it.
/// The round avatar uses the upper middle, where a full-body drawing keeps the head.
class _HeadCrop extends StatefulWidget {
  const _HeadCrop({required this.image, required this.size, required this.crop, required this.fallback});

  final ImageProvider image;
  final double size;
  final AvatarCrop? crop;
  final Widget fallback;

  @override
  State<_HeadCrop> createState() => _HeadCropState();
}

class _HeadCropState extends State<_HeadCrop> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;
  ImageProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  @override
  void didUpdateWidget(covariant _HeadCrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _listen();
  }

  void _listen() {
    if (_provider == widget.image && _stream != null) return;
    _stop();
    _provider = widget.image;
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    _stream = stream;
    _listener = ImageStreamListener((info, _) {
      if (!mounted) {
        info.dispose();
        return;
      }
      setState(() {
        _info?.dispose();
        _info = info;
      });
    });
    stream.addListener(_listener!);
  }

  void _stop() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
    _stream = null;
  }

  @override
  void dispose() {
    _stop();
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) return widget.fallback;
    final width = info.image.width.toDouble();
    final height = info.image.height.toDouble();
    final crop = (widget.crop ?? AvatarCrop.automatic(width, height)).clampTo(width, height);
    return AvatarRegionImage(
      image: widget.image,
      imageWidth: width,
      imageHeight: height,
      crop: crop,
      size: widget.size,
    );
  }
}

class _EditMessageDialog extends StatefulWidget {
  const _EditMessageDialog(this.initial);

  final String initial;

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑消息'),
      content: TextField(controller: _controller, autofocus: true, minLines: 3, maxLines: 10),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, _controller.text), child: const Text('保存')),
      ],
    );
  }
}
