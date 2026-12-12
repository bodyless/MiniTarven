import 'prompt_turns.dart';

/// 酒馆在发出 Chat Completion 之前做的提示词后处理。
///
/// `merge` 把相邻且角色相同的消息用空行拼成一条，并把 `name` 折进正文。
/// 这就是服务端日志里 “Applying custom prompt post-processing of type merge” 的那一步。
class PreparedMessage {
  PreparedMessage(this.role, this.content, {this.name, this.label = ''});

  String role;
  String content;
  String? name;
  String label;

  PreparedMessage copy() => PreparedMessage(role, content, name: name, label: label);
}

const promptPlaceholder = "Let's get started.";

List<PreparedMessage> postProcessPrompt(
  List<PreparedMessage> messages, {
  required String type,
  required String charName,
  required String userName,
}) {
  switch (type) {
    case 'merge':
      return mergeMessages(messages, charName: charName, userName: userName);
    case 'semi':
      return mergeMessages(messages, charName: charName, userName: userName, strict: true);
    case 'strict':
      return mergeMessages(messages, charName: charName, userName: userName, strict: true, placeholders: true);
    case 'single':
      return mergeMessages(messages, charName: charName, userName: userName, strict: true, single: true);
    default:
      return foldNames(messages, charName: charName, userName: userName);
  }
}

/// 相邻、没有名字的系统消息收成一条。对应酒馆的 `squash_system_messages`。
List<PreparedMessage> squashUnnamedSystems(List<PreparedMessage> messages) {
  final squashed = <PreparedMessage>[];
  for (final message in messages) {
    if (message.role == 'system' && message.content.isEmpty) continue;
    final canSquash = message.role == 'system' && (message.name == null || message.name!.isEmpty);
    if (canSquash && squashed.isNotEmpty) {
      final last = squashed.last;
      final lastCanSquash = last.role == 'system' && (last.name == null || last.name!.isEmpty);
      if (lastCanSquash) {
        last.content = '${last.content}\n${message.content}';
        last.label = joinLabels([last.label, message.label]);
        continue;
      }
    }
    squashed.add(message.copy());
  }
  return squashed;
}

List<PreparedMessage> foldNames(
  List<PreparedMessage> messages, {
  required String charName,
  required String userName,
}) {
  return [for (final message in messages) _foldName(message.copy(), charName: charName, userName: userName)];
}

List<PreparedMessage> mergeMessages(
  List<PreparedMessage> messages, {
  required String charName,
  required String userName,
  bool strict = false,
  bool placeholders = false,
  bool single = false,
}) {
  final prepared = <PreparedMessage>[];
  for (final source in messages) {
    final message = source.copy();
    if (message.role == 'system' && message.name == 'example_assistant') {
      _prefixIfMissing(message, charName);
    }
    if (message.role == 'system' && message.name == 'example_user') {
      _prefixIfMissing(message, userName);
    }
    if (message.name != null && message.name!.isNotEmpty && message.role != 'system') {
      _prefixIfMissing(message, message.name!);
    }
    if (single) {
      if (message.role == 'assistant') _prefixIfMissing(message, charName);
      if (message.role == 'user') _prefixIfMissing(message, userName);
      message.role = 'user';
    }
    message.name = null;
    prepared.add(message);
  }

  final merged = <PreparedMessage>[];
  for (final message in prepared) {
    if (merged.isNotEmpty && merged.last.role == message.role && message.content.isNotEmpty) {
      merged.last.content = '${merged.last.content}\n\n${message.content}';
      merged.last.label = joinLabels([merged.last.label, message.label]);
    } else {
      merged.add(message);
    }
  }

  if (merged.isEmpty) {
    merged.add(PreparedMessage('user', promptPlaceholder));
  }

  if (strict) {
    for (var i = 0; i < merged.length; i++) {
      if (i > 0 && merged[i].role == 'system') merged[i].role = 'user';
    }
    if (placeholders && merged.isNotEmpty) {
      if (merged.first.role == 'system' && (merged.length == 1 || merged[1].role != 'user')) {
        merged.insert(1, PreparedMessage('user', promptPlaceholder));
      } else if (merged.first.role != 'system' && merged.first.role != 'user') {
        merged.insert(0, PreparedMessage('user', promptPlaceholder));
      }
    }
    return mergeMessages(merged, charName: charName, userName: userName);
  }

  return merged;
}

PreparedMessage _foldName(PreparedMessage message, {required String charName, required String userName}) {
  if (message.role == 'system' && message.name == 'example_assistant') {
    _prefixIfMissing(message, charName);
  } else if (message.role == 'system' && message.name == 'example_user') {
    _prefixIfMissing(message, userName);
  } else if (message.name != null && message.name!.isNotEmpty && message.role != 'system') {
    _prefixIfMissing(message, message.name!);
  }
  message.name = null;
  return message;
}

void _prefixIfMissing(PreparedMessage message, String prefix) {
  if (prefix.isEmpty) return;
  if (message.content.startsWith('$prefix: ')) return;
  message.content = '$prefix: ${message.content}';
}
