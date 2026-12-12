import 'dart:convert';

/// 和 SillyTavern 的 `group_activation_strategy` 用同一套数字。
const groupStrategyNatural = 0;
const groupStrategyList = 1;
const groupStrategyManual = 2;
const groupStrategyPooled = 3;

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    List<String>? swipes,
    this.swipeIndex = 0,
    this.reasoning = '',
    this.speakerId = '',
    this.name = '',
    DateTime? createdAt,
  })  : swipes = swipes ?? <String>[content],
        createdAt = createdAt ?? DateTime.now();

  String id;
  String role;
  String content;
  List<String> swipes;
  int swipeIndex;
  String reasoning;

  /// 群聊里这句话是谁说的。一对一留空，界面仍用这场聊天的角色。
  String speakerId;

  /// 发出时的显示名。群聊的角色消息会写上，避免后来改名对不上。
  String name;
  DateTime createdAt;

  bool get isUser => role == 'user';

  factory ChatMessage.user(String id, String content) {
    return ChatMessage(id: id, role: 'user', content: content, swipes: [content]);
  }

  factory ChatMessage.assistant(
    String id,
    String content, {
    List<String>? swipes,
    int swipeIndex = 0,
    String speakerId = '',
    String name = '',
  }) {
    return ChatMessage(
      id: id,
      role: 'assistant',
      content: content,
      swipes: swipes ?? [content],
      swipeIndex: swipeIndex,
      speakerId: speakerId,
      name: name,
    );
  }

  void showSwipe(int index) {
    if (swipes.isEmpty) return;
    final next = index.clamp(0, swipes.length - 1);
    swipeIndex = next;
    content = swipes[next];
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'swipes': swipes,
        'swipeIndex': swipeIndex,
        'reasoning': reasoning,
        'speakerId': speakerId,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final swipesRaw = json['swipes'];
    final swipes = swipesRaw is List
        ? swipesRaw.map((e) => e.toString()).toList()
        : <String>[(json['content'] ?? '').toString()];
    return ChatMessage(
      id: (json['id'] ?? '').toString(),
      role: (json['role'] ?? 'assistant').toString(),
      content: (json['content'] ?? '').toString(),
      swipes: swipes,
      swipeIndex: json['swipeIndex'] is num ? (json['swipeIndex'] as num).toInt() : 0,
      reasoning: (json['reasoning'] ?? '').toString(),
      speakerId: (json['speakerId'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

class ChatSession {
  ChatSession({
    required this.id,
    required this.characterId,
    required this.title,
    required this.userName,
    required List<ChatMessage> messages,
    required this.createdAt,
    required this.updatedAt,
    List<String>? lastActivated,
    this.isGroup = false,
    List<String>? memberIds,
    List<String>? disabledMemberIds,
    this.activationStrategy = groupStrategyNatural,
    this.allowSelfResponses = false,
  })  : messages = List<ChatMessage>.of(messages),
        lastActivated = lastActivated ?? <String>[],
        memberIds = List<String>.of(memberIds ?? const []),
        disabledMemberIds = List<String>.of(disabledMemberIds ?? const []);

  String id;
  String characterId;
  String title;
  String userName;
  List<ChatMessage> messages;
  DateTime createdAt;
  DateTime updatedAt;
  List<String> lastActivated;

  /// 群聊和一对一存在同一份聊天文件里。转成群之后不能再变回去。
  bool isGroup;

  /// 成员顺序就是列表顺序。第一位同时写在 [characterId]，方便旧逻辑找到一张卡。
  List<String> memberIds;

  /// 静音的成员不参与自动接话，点「让 TA 说」仍然可以。
  List<String> disabledMemberIds;

  /// 和酒馆一致：0 自然、1 列表、2 手动、3 轮流补位。
  int activationStrategy;
  bool allowSelfResponses;

  ChatSession copy() => ChatSession.fromJson(jsonDecode(jsonEncode(toJson())) as Map);

  Map<String, dynamic> toJson() => {
        'id': id,
        'characterId': characterId,
        'title': title,
        'userName': userName,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'lastActivated': lastActivated,
        'isGroup': isGroup,
        'memberIds': memberIds,
        'disabledMemberIds': disabledMemberIds,
        'activationStrategy': activationStrategy,
        'allowSelfResponses': allowSelfResponses,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map raw) {
    final json = raw.map((key, value) => MapEntry(key.toString(), value));
    final messagesRaw = json['messages'];
    final activated = json['lastActivated'];
    return ChatSession(
      id: (json['id'] ?? '').toString(),
      characterId: (json['characterId'] ?? '').toString(),
      title: (json['title'] ?? '聊天').toString(),
      userName: (json['userName'] ?? '你').toString(),
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()) ?? DateTime.now(),
      updatedAt: DateTime.tryParse((json['updatedAt'] ?? '').toString()) ?? DateTime.now(),
      lastActivated: activated is List ? activated.map((e) => e.toString()).toList() : [],
      isGroup: json['isGroup'] == true,
      memberIds: _stringList(json['memberIds']),
      disabledMemberIds: _stringList(json['disabledMemberIds']),
      activationStrategy: json['activationStrategy'] is num ? (json['activationStrategy'] as num).toInt() : groupStrategyNatural,
      allowSelfResponses: json['allowSelfResponses'] == true,
      messages: messagesRaw is List
          ? [
              for (final item in messagesRaw)
                if (item is Map) ChatMessage.fromJson(item.map((k, v) => MapEntry(k.toString(), v))),
            ]
          : [],
    );
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return <String>[];
  return value.map((item) => item.toString()).where((item) => item.isNotEmpty).toList();
}
