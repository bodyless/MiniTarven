import 'dart:convert';

import 'package:mini_tarven/logic/prompt_builder.dart';
import 'package:mini_tarven/models/app_settings.dart';

/// 选项回复：一次补全，让模型代替用户写出若干条下一句。
///
/// 不按个数各请求一次。1 到 4 条共享同一段上下文，一次往返更快，也能在同一条指令里要求彼此不同。
/// 上下文沿用当前聊天的 [PromptBuilder] 结果（角色、人设、世界书、历史都在）。
/// 普通补全里 assistant 是角色，模型会接着写角色。这里先把 user 和 assistant 对调，
/// 再追加一条 system，让续写站在用户这一侧。输出约定为编号列表。
/// 编号解析失败时再试 JSON 数组，再不行就按非空行收。不依赖 response_format，本地接口也能用。
/// 候选不写入聊天记录。默认点选放进输入框；打开「选择后立即发送」才直接发出去。
class OptionReplyConfig {
  const OptionReplyConfig({
    this.enabled = true,
    this.sendImmediately = false,
    int replyCount = defaultCount,
  }) : replyCount = replyCount < minCount
            ? minCount
            : replyCount > maxCount
                ? maxCount
                : replyCount;

  static const id = 'option_reply';
  static const minCount = 1;
  static const maxCount = 4;
  static const defaultCount = 3;

  /// 没写过配置时默认开启，聊天里就能看到灯泡。关掉后按钮消失。
  final bool enabled;

  /// 点一条选项后直接发送。默认先放进输入框。
  final bool sendImmediately;
  final int replyCount;

  factory OptionReplyConfig.fromSettings(AppSettings settings) {
    return OptionReplyConfig.fromMap(settings.plugins[id]);
  }

  factory OptionReplyConfig.fromMap(Object? raw) {
    if (raw is! Map) return const OptionReplyConfig();
    final enabled = raw['enabled'];
    final sendImmediately = raw['sendImmediately'];
    return OptionReplyConfig(
      enabled: enabled is bool ? enabled : true,
      sendImmediately: sendImmediately is bool ? sendImmediately : false,
      replyCount: clampReplyCount(raw['replyCount']),
    );
  }

  OptionReplyConfig copyWith({bool? enabled, bool? sendImmediately, int? replyCount}) {
    return OptionReplyConfig(
      enabled: enabled ?? this.enabled,
      sendImmediately: sendImmediately ?? this.sendImmediately,
      replyCount: replyCount ?? this.replyCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'sendImmediately': sendImmediately,
        'replyCount': replyCount,
      };
}

bool optionReplyEnabled(AppSettings settings) => OptionReplyConfig.fromSettings(settings).enabled;

/// 个数只接受 1 到 4。空值或非法值用默认 3。
int clampReplyCount(Object? value) {
  if (value == null) return OptionReplyConfig.defaultCount;
  final parsed = value is num ? value.toInt() : int.tryParse(value.toString());
  if (parsed == null) return OptionReplyConfig.defaultCount;
  if (parsed < OptionReplyConfig.minCount) return OptionReplyConfig.minCount;
  if (parsed > OptionReplyConfig.maxCount) return OptionReplyConfig.maxCount;
  return parsed;
}

/// 先对调 user / assistant，再把指令接在最后。
/// 不要只追加指令：主提示要求写角色的下一句，assistant 又是角色，模型仍会用角色的视角。
/// system 保持原样，人设和世界书还在。不要把这条指令并进第一条 system。
List<PromptTurn> withOptionReplyRequest(List<PromptTurn> turns, String instruction) {
  final swapped = [
    for (final turn in turns)
      PromptTurn(_roleAsUser(turn.role), turn.content),
  ];
  final text = instruction.trim();
  if (text.isEmpty) return swapped;
  return [...swapped, PromptTurn('system', text)];
}

/// assistant 改成用户说过的话，user 改成角色说过的话。模型续写的 assistant 就是用户。
String _roleAsUser(String role) {
  return switch (role) {
    'user' => 'assistant',
    'assistant' => 'user',
    _ => role,
  };
}

String optionReplyInstruction({
  required int count,
  required String userName,
  required String charName,
  String draft = '',
}) {
  final replies = clampReplyCount(count);
  final user = userName.trim().isEmpty ? '你' : userName.trim();
  final character = charName.trim().isEmpty ? '角色' : charName.trim();
  final buffer = StringBuffer()
    ..writeln('现在起你就是用户「$user」，站在$user这一侧说话。')
    ..writeln('对话记录里，assistant 是$user已经说过的话，user 是$character说过的话。')
    ..writeln('前面若要求写下$character的下一句，这次不算，改由$user来说。')
    ..writeln('请以$user的身份、口吻和人设，写出恰好 $replies 条不同的下一句，是$user即将发给$character的话。')
    ..writeln('要求：')
    ..writeln('- 每条单独一行，用「1. 」这种编号')
    ..writeln('- 只写$user自己会发出去的正文。不要写$character的回复、动作或想法，不要解释，不要加引号')
    ..writeln('- 各条在语气、态度或内容上要有明显差别')
    ..write('- 顺着当前对话，由$user接着说');
  final pending = draft.trim();
  if (pending.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('用户输入框里已有草稿，可以参考，也可以另写：')
      ..write(pending);
  }
  return buffer.toString();
}

/// 流式过程中只解析正文。思维链通常先到，这时拿去解析会先闪出思维链，正文一来又被清掉。
/// 生成结束后正文仍是空的，才用思维链兜底。
String optionReplySource({
  required String text,
  required String reasoning,
  required bool allowReasoning,
}) {
  if (text.trim().isNotEmpty) return text;
  if (!allowReasoning) return '';
  return reasoning;
}

/// 从模型原文里取出至多 [count] 条用户回复。
List<String> parseOptionReplies(String raw, int count) {
  final limit = clampReplyCount(count);
  final numbered = _collectNumbered(raw, limit);
  if (numbered.isNotEmpty) return numbered;
  final fromJson = _collectJson(raw, limit);
  if (fromJson.isNotEmpty) return fromJson;
  return _collectPlainLines(raw, limit);
}

final _numberedLine = RegExp(r'^(\d+)\s*[\.、．\)）]\s*(.+)$');
final _markdownMarks = RegExp(r'[*_`]');
final _preamble = RegExp(r'^(以下|如下|这些|选项|回复|候选|here are|options)', caseSensitive: false);

List<String> _collectNumbered(String raw, int limit) {
  final options = <String>[];
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    final match = _numberedLine.firstMatch(_plain(line));
    if (match == null) continue;
    _addOption(options, match.group(2)!, limit);
  }
  return options;
}

List<String> _collectJson(String raw, int limit) {
  final start = raw.indexOf('[');
  final end = raw.lastIndexOf(']');
  if (start < 0 || end <= start) return const [];
  Object? decoded;
  try {
    decoded = jsonDecode(raw.substring(start, end + 1));
  } catch (_) {
    return const [];
  }
  if (decoded is! List) return const [];
  final options = <String>[];
  for (final item in decoded) {
    if (item is String || item is num) _addOption(options, item.toString(), limit);
  }
  return options;
}

List<String> _collectPlainLines(String raw, int limit) {
  final options = <String>[];
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    final text = _plain(line);
    if (text.isEmpty || _isPreamble(text)) continue;
    _addOption(options, text, limit);
  }
  return options;
}

void _addOption(List<String> into, String raw, int limit) {
  if (into.length >= limit) return;
  final text = unwrapReply(raw);
  if (text.isEmpty || into.contains(text)) return;
  into.add(text);
}

String _plain(String line) => line.replaceAll(_markdownMarks, '').trim();

bool _isPreamble(String text) {
  if (!text.endsWith('：') && !text.endsWith(':')) return false;
  return _preamble.hasMatch(text);
}

String unwrapReply(String raw) {
  var text = raw.trim();
  const wrappers = <(String, String)>[
    ('「', '」'),
    ('『', '』'),
    ('“', '”'),
    ('"', '"'),
    ("'", "'"),
  ];
  for (final (open, close) in wrappers) {
    if (text.length < open.length + close.length) continue;
    if (!text.startsWith(open) || !text.endsWith(close)) continue;
    text = text.substring(open.length, text.length - close.length).trim();
    break;
  }
  return text;
}
