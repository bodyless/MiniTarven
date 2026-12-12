import 'world_info_engine.dart';

class PromptTurn {
  const PromptTurn(this.role, this.content, {this.label = '', this.speaker = ''});

  final String role;
  final String content;

  /// 预览用来源说明这段文字。发给模型的请求不带这个字段。
  final String label;

  /// 完成模式要把这个名字折进正文。群聊里每个角色各写各的，不能全用当前说话人。
  final String speaker;

  Map<String, String> toApi() => {'role': role, 'content': content};
}

class BuiltPrompt {
  const BuiltPrompt({
    required this.turns,
    required this.activated,
    this.withheld = const [],
  });

  final List<PromptTurn> turns;
  final List<String> activated;

  /// 预设里有、但这次没有发给模型的原文。例如被角色卡系统提示整段换掉的主提示。
  final List<PromptTurn> withheld;

  int get characters => turns.fold(0, (sum, turn) => sum + turn.content.length);
}

String joinLabels(Iterable<String> labels) {
  final seen = <String>[];
  for (final label in labels) {
    final text = label.trim();
    if (text.isEmpty || seen.contains(text)) continue;
    seen.add(text);
  }
  return seen.join('、');
}

/// 深度 0 插在最新一条之后，深度 1 紧挨在它前面。和酒馆的反向插入一致。
List<PromptTurn> injectAtDepth(List<PromptTurn> chronological, List<DepthInjection> injections) {
  if (injections.isEmpty) return chronological;
  final reversed = chronological.reversed.toList();
  final depths = injections.map((item) => item.depth < 0 ? 0 : item.depth).toSet().toList()..sort();
  var inserted = 0;
  for (final depth in depths) {
    final at = injections.where((item) => (item.depth < 0 ? 0 : item.depth) == depth);
    final roleMessages = <PromptTurn>[];
    for (final role in [0, 1, 2]) {
      final parts = at.where((item) => item.role == role && item.content.trim().isNotEmpty).toList();
      final text = parts.map((item) => item.content.trim()).join('\n');
      if (text.isEmpty) continue;
      final name = switch (role) {
        1 => 'user',
        2 => 'assistant',
        _ => 'system',
      };
      roleMessages.add(PromptTurn(name, text, label: joinLabels(parts.map((item) => item.label))));
    }
    if (roleMessages.isEmpty) continue;
    var index = depth + inserted;
    if (index > reversed.length) index = reversed.length;
    reversed.insertAll(index, roleMessages);
    inserted += roleMessages.length;
  }
  return reversed.reversed.toList();
}
