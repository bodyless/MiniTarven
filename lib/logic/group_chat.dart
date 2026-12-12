import 'dart:math';

import '../models/chat_session.dart';
import '../models/sampler_preset.dart';

/// 这次生成要换成哪一位成员的卡，以及群里其他人的名字。
class GroupPrompt {
  const GroupPrompt({
    required this.memberNames,
    required this.unmutedNames,
    required this.nudge,
    required this.opener,
  });

  /// 含已静音。`{{group}}` 和群聊里的 `{{charIfNotGroup}}` 用这份。
  final List<String> memberNames;

  /// 未静音。`{{groupNotMuted}}` 用这份。
  final List<String> unmutedNames;

  /// 贴在聊天记录末尾，逼当前这位开口。空字符串表示不加。
  final String nudge;

  /// 取代一对一的「新聊天开头」。
  final String opener;

  String get group => memberNames.join(', ');

  String get groupNotMuted => unmutedNames.join(', ');
}

class GroupCandidate {
  const GroupCandidate({
    required this.id,
    required this.name,
    this.talkativeness = defaultTalkativeness,
  });

  final String id;
  final String name;
  final double talkativeness;

  static const defaultTalkativeness = 0.5;
}

/// 名字和已有群聊撞车时在后面加序号。当前这场自己的旧标题不要放进 [taken]。
String uniqueGroupTitle(String base, Iterable<String> taken) {
  final used = taken.toSet();
  if (!used.contains(base)) return base;
  var index = 2;
  while (used.contains('$base $index')) {
    index++;
  }
  return '$base $index';
}

/// 把一场一对一就地转成群。已有的角色回复记到这个角色名下。
void applyGroupConversion(
  ChatSession chat, {
  required String speakerName,
  required Iterable<String> takenTitles,
}) {
  chat.isGroup = true;
  if (chat.characterId.isNotEmpty && !chat.memberIds.contains(chat.characterId)) {
    chat.memberIds.insert(0, chat.characterId);
  }
  chat.activationStrategy = groupStrategyNatural;
  chat.allowSelfResponses = false;
  for (final message in chat.messages) {
    if (message.isUser) continue;
    if (message.speakerId.trim().isEmpty) message.speakerId = chat.characterId;
    if (message.name.trim().isEmpty) message.name = speakerName;
  }
  chat.title = uniqueGroupTitle('群聊: $speakerName', takenTitles);
}

String messageSpeaker(
  ChatMessage message, {
  required String userName,
  required String fallbackCharName,
}) {
  if (message.isUser) {
    final named = message.name.trim();
    return named.isEmpty ? userName : named;
  }
  final named = message.name.trim();
  return named.isEmpty ? fallbackCharName : named;
}

/// 正文里要不要写上「名字: 」。完成模式的名字由后处理折进去，这里不加。
bool prefixSpeakerInContent({
  required int namesBehavior,
  required bool group,
  required bool isUser,
}) {
  switch (namesBehavior) {
    case SamplerPreset.namesNone:
      return false;
    case SamplerPreset.namesContent:
      return true;
    case SamplerPreset.namesCompletion:
      return false;
    default:
      return group && !isUser;
  }
}

int namesBehaviorOf({int? presetBehavior, required bool namesInChat}) {
  if (presetBehavior != null && presetBehavior != SamplerPreset.namesDefault) return presetBehavior;
  return namesInChat ? SamplerPreset.namesContent : SamplerPreset.namesDefault;
}

/// 除了正在说话的这位，其余参与者。用户也算一位。
String notCharNames({
  required String userName,
  required String charName,
  required List<String> memberNames,
}) {
  final names = <String>[];
  void add(String value) {
    final text = value.trim();
    if (text.isEmpty || text == charName || names.contains(text)) return;
    names.add(text);
  }

  add(userName);
  for (final name in memberNames) {
    add(name);
  }
  return names.join(', ');
}

/// 按酒馆的激活策略决定这一轮谁开口。返回的是成员 id，顺序就是发言顺序。
List<String> activateGroupMembers({
  required List<GroupCandidate> members,
  required int strategy,
  required String input,
  required bool allowSelfResponses,
  required bool isUserInput,
  required List<ChatMessage> messages,
  double Function()? nextDouble,
  int Function(int max)? nextInt,
}) {
  if (members.isEmpty) return const [];
  final random = Random();
  double rollDouble() => nextDouble != null ? nextDouble() : random.nextDouble();
  int rollInt(int max) => nextInt != null ? nextInt(max) : random.nextInt(max);
  switch (strategy) {
    case groupStrategyList:
      return _uniqueIds(members);
    case groupStrategyManual:
      if (isUserInput) return const [];
      final pool = [...members];
      _shuffle(pool, rollInt);
      return [pool.first.id];
    case groupStrategyPooled:
      return _activatePooled(members, messages, isUserInput, rollInt);
    default:
      return _activateNatural(
        members: members,
        input: input,
        allowSelfResponses: allowSelfResponses,
        isUserInput: isUserInput,
        messages: messages,
        nextDouble: rollDouble,
        nextInt: rollInt,
      );
  }
}

/// 重写或继续写时，接着上一位开口的成员。找不到就用成员表的第一位。
String? swipeSpeakerId(List<ChatMessage> messages, List<String> memberIds) {
  if (memberIds.isEmpty) return null;
  for (final message in messages.reversed) {
    if (message.isUser) continue;
    final id = message.speakerId.trim();
    if (id.isNotEmpty && memberIds.contains(id)) return id;
  }
  return memberIds.first;
}

List<String> _activateNatural({
  required List<GroupCandidate> members,
  required String input,
  required bool allowSelfResponses,
  required bool isUserInput,
  required List<ChatMessage> messages,
  required double Function() nextDouble,
  required int Function(int max) nextInt,
}) {
  final banned = _bannedName(
    allowSelfResponses: allowSelfResponses,
    isUserInput: isUserInput,
    messages: messages,
  );
  bool bannedMember(GroupCandidate member) => banned != null && member.name == banned;

  final activated = <String>[];
  if (input.isNotEmpty) {
    for (final member in members) {
      if (bannedMember(member)) continue;
      if (_nameMentioned(input, member.name)) activated.add(member.id);
    }
  }

  final shuffled = [...members];
  _shuffle(shuffled, nextInt);
  final chatty = <GroupCandidate>[];
  for (final member in shuffled) {
    if (bannedMember(member)) continue;
    if (member.talkativeness >= nextDouble()) activated.add(member.id);
    if (member.talkativeness > 0) chatty.add(member);
  }

  final pool = chatty.isNotEmpty ? chatty : members.where((member) => !bannedMember(member)).toList();
  var retries = 0;
  while (activated.isEmpty && pool.isNotEmpty && retries < pool.length) {
    retries++;
    activated.add(pool[nextInt(pool.length)].id);
  }
  return _dedupe(activated);
}

List<String> _activatePooled(
  List<GroupCandidate> members,
  List<ChatMessage> messages,
  bool isUserInput,
  int Function(int max) nextInt,
) {
  final spoken = <String>[];
  if (!isUserInput) {
    for (final message in messages.reversed) {
      if (message.isUser) break;
      final id = message.speakerId.trim();
      if (id.isNotEmpty) spoken.add(id);
    }
  }
  final fresh = members.where((member) => !spoken.contains(member.id)).toList();
  if (fresh.isNotEmpty) return [fresh[nextInt(fresh.length)].id];

  var pool = members;
  final lastId = spoken.isEmpty ? null : spoken.first;
  if (members.length > 1 && lastId != null) {
    final others = members.where((member) => member.id != lastId).toList();
    if (others.isNotEmpty) pool = others;
  }
  if (pool.isEmpty) return const [];
  return [pool[nextInt(pool.length)].id];
}

String? _bannedName({
  required bool allowSelfResponses,
  required bool isUserInput,
  required List<ChatMessage> messages,
}) {
  if (isUserInput || allowSelfResponses || messages.isEmpty) return null;
  final last = messages.last;
  if (last.isUser) return null;
  final name = last.name.trim();
  return name.isEmpty ? null : name;
}

/// 英文名按词点名。没有拉丁词的名字（例如中文）整段出现在输入里也算点到。
bool _nameMentioned(String input, String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || input.isEmpty) return false;
  final nameWords = _words(trimmed);
  if (nameWords.isEmpty) return input.toLowerCase().contains(trimmed.toLowerCase());
  final inputWords = _words(input).toSet();
  for (final word in nameWords) {
    if (inputWords.contains(word)) return true;
  }
  return false;
}

final _wordPattern = RegExp(r'\b\w+\b', caseSensitive: false);

List<String> _words(String value) {
  if (value.isEmpty) return const [];
  return [for (final match in _wordPattern.allMatches(value)) match.group(0)!.toLowerCase()];
}

List<String> _uniqueIds(List<GroupCandidate> members) {
  return _dedupe([for (final member in members) member.id]);
}

List<String> _dedupe(List<String> ids) {
  final seen = <String>{};
  return [for (final id in ids) if (seen.add(id)) id];
}

void _shuffle(List<GroupCandidate> members, int Function(int max) nextInt) {
  for (var index = members.length - 1; index > 0; index--) {
    final swap = nextInt(index + 1);
    final current = members[index];
    members[index] = members[swap];
    members[swap] = current;
  }
}

String groupStrategyLabel(int strategy) {
  switch (strategy) {
    case groupStrategyList:
      return '列表顺序';
    case groupStrategyManual:
      return '手动';
    case groupStrategyPooled:
      return '轮流补位';
    default:
      return '自然顺序';
  }
}
