import 'package:flutter/widgets.dart';

import '../logic/group_chat.dart';
import '../logic/prompt_builder.dart';
import '../models/app_settings.dart';
import '../models/character_card.dart';
import '../models/chat_session.dart';
import '../models/world_book.dart';
import '../services/llm_client.dart';

/// 插件能看到的这一次聊天。核心把接口、角色和历史交出来，插件自己决定怎么用。
class PluginChatContext {
  const PluginChatContext({
    required this.settings,
    required this.character,
    required this.worlds,
    required this.history,
    required this.draft,
    required this.prompts,
    required this.llm,
    required this.bindGeneration,
    required this.notify,
    required this.isMounted,
    this.group,
  });

  final AppSettings settings;
  final CharacterCard character;
  final List<WorldBook> worlds;
  final List<ChatMessage> history;
  final String draft;
  final PromptBuilder prompts;
  final LlmClient llm;

  /// 占用或放开聊天里的停止按钮。传 null 表示这次生成结束。
  final void Function(LlmGeneration? generation) bindGeneration;
  final void Function(String message) notify;
  final bool Function() isMounted;

  /// 群聊才有。选项回复沿用同一份成员名字和催促句。
  final GroupPrompt? group;
}

/// 一个可拆卸的附加功能。实现放在 `lib/plugins/<id>/`，这里只规定核心要调用的面。
abstract class TavernPlugin {
  String get id;
  String get name;
  String get summary;

  bool showsComposerButton(AppSettings settings);
  IconData get composerIcon;
  String get composerTooltip;

  /// 设置页里的一块。总开关关掉时，不要再画出它下面的子项，只留总开关本身。
  Widget buildSettings({
    required Object? raw,
    required void Function(Map<String, dynamic> value) onChanged,
  });

  /// 点了输入栏上的按钮。返回的文字由聊天处理：默认放进输入框，[ComposerPick.sendImmediately] 为真时直接发送。
  Future<ComposerPick?> runComposer(BuildContext context, PluginChatContext chat);
}

/// 输入栏插件选出的一条文字。
class ComposerPick {
  const ComposerPick({required this.text, this.sendImmediately = false});

  final String text;
  final bool sendImmediately;
}
