import '../models/tag_visual_rule.dart';

/// 一段已经按标签规则拆开的文字。[color] 为空时沿用气泡默认颜色。
class TagTextRun {
  const TagTextRun(this.text, [this.color]);

  final String text;
  final int? color;

  @override
  bool operator ==(Object other) =>
      other is TagTextRun && other.text == text && other.color == color;

  @override
  int get hashCode => Object.hash(text, color);

  @override
  String toString() => 'TagTextRun($text, $color)';
}

/// 标签嵌套超过这层就不再解释，整段按普通文字留下，避免过深的标记撑爆调用栈。
const maxTagVisualDepth = 32;

final _singleLetter = RegExp(r'^\p{L}$', unicode: true);

/// 标签名：文字或下划线开头，后面可以是文字、数字、下划线、连字符。不含尖括号。
bool isValidTagName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed.length > TagVisualRule.maxNameLength) {
    return false;
  }
  final units = trimmed.codeUnits;
  if (!_isNameStart(units.first)) return false;
  for (var index = 1; index < units.length; index++) {
    if (!_isNamePart(units[index])) return false;
  }
  return true;
}

bool tagNameTaken(List<TagVisualRule> rules, String name, {String? exceptId}) {
  final key = name.trim().toLowerCase();
  for (final rule in rules) {
    if (rule.id == exceptId) continue;
    if (rule.name.trim().toLowerCase() == key) return true;
  }
  return false;
}

/// 把原文拆成气泡用的富文本。消息正文本身不会被改写。
///
/// 配过的标签写成 `<名字>……</名字>`。可见时去掉尖括号，里面的字用规则颜色；
/// 不可见时连标签带里面的字都不出现。没配过的、还没闭合的标签保持原样，
/// 这样流式输出写到一半时不会把半截标签吞掉。里层颜色盖过外层。
List<TagTextRun> renderTagVisual(String source, List<TagVisualRule> rules) {
  final index = <String, TagVisualRule>{};
  for (final rule in rules) {
    if (!isValidTagName(rule.name)) continue;
    index.putIfAbsent(rule.name.trim().toLowerCase(), () => rule);
  }
  final runs = <TagTextRun>[];
  _scan(source, 0, source.length, index, null, 0, runs);
  return _merge(runs);
}

/// 朗读用的文字。隐藏标签整段不读；其余成对或单独的标签只留下里面的字，不读尖括号和标签名。
String spokenTagText(String source, List<TagVisualRule> rules) {
  final visible = StringBuffer();
  for (final run in renderTagVisual(source, rules)) {
    visible.write(run.text);
  }
  return _stripTagMarkers(visible.toString()).trim();
}

String _stripTagMarkers(String source) {
  final buffer = StringBuffer();
  var index = 0;
  while (index < source.length) {
    if (source.codeUnitAt(index) == _lt) {
      final open = _openMark(source, index, source.length);
      if (open != null) {
        index = open.end;
        continue;
      }
      final close = _closeMark(source, index, source.length);
      if (close != null) {
        index = close.end;
        continue;
      }
    }
    buffer.writeCharCode(source.codeUnitAt(index));
    index++;
  }
  return buffer.toString();
}

const _lt = 0x3C;
const _gt = 0x3E;
const _slash = 0x2F;
const _underscore = 0x5F;
const _hyphen = 0x2D;

bool _isLetter(int unit) {
  if (unit >= 0x41 && unit <= 0x5A) return true;
  if (unit >= 0x61 && unit <= 0x7A) return true;
  if (unit < 0x80 || (unit >= 0xD800 && unit <= 0xDFFF)) return false;
  return _singleLetter.hasMatch(String.fromCharCode(unit));
}

bool _isNameStart(int unit) => unit == _underscore || _isLetter(unit);

bool _isNamePart(int unit) {
  if (_isNameStart(unit) || unit == _hyphen) return true;
  return unit >= 0x30 && unit <= 0x39;
}

class _TagMark {
  const _TagMark(this.name, this.end);

  final String name;
  final int end;
}

_TagMark? _openMark(String source, int index, int end) {
  if (index >= end || source.codeUnitAt(index) != _lt) return null;
  var cursor = index + 1;
  if (cursor >= end || source.codeUnitAt(cursor) == _slash) return null;
  final nameStart = cursor;
  if (!_isNameStart(source.codeUnitAt(cursor))) return null;
  cursor++;
  while (cursor < end && _isNamePart(source.codeUnitAt(cursor))) {
    cursor++;
  }
  if (cursor >= end || source.codeUnitAt(cursor) != _gt) return null;
  return _TagMark(source.substring(nameStart, cursor), cursor + 1);
}

_TagMark? _closeMark(String source, int index, int end) {
  if (index >= end || source.codeUnitAt(index) != _lt) return null;
  var cursor = index + 1;
  if (cursor >= end || source.codeUnitAt(cursor) != _slash) return null;
  cursor++;
  final nameStart = cursor;
  if (cursor >= end || !_isNameStart(source.codeUnitAt(cursor))) return null;
  cursor++;
  while (cursor < end && _isNamePart(source.codeUnitAt(cursor))) {
    cursor++;
  }
  if (cursor >= end || source.codeUnitAt(cursor) != _gt) return null;
  return _TagMark(source.substring(nameStart, cursor), cursor + 1);
}

/// 找到与 [name] 配对的闭合标签。同名嵌套会先把里层配对掉。
({int start, int end})? _matchingClose(
  String source,
  int from,
  int end,
  String name,
) {
  final key = name.toLowerCase();
  var depth = 1;
  var index = from;
  while (index < end) {
    if (source.codeUnitAt(index) != _lt) {
      index++;
      continue;
    }
    final open = _openMark(source, index, end);
    if (open != null && open.name.toLowerCase() == key) {
      depth++;
      index = open.end;
      continue;
    }
    final close = _closeMark(source, index, end);
    if (close != null && close.name.toLowerCase() == key) {
      depth--;
      if (depth == 0) return (start: index, end: close.end);
      index = close.end;
      continue;
    }
    index++;
  }
  return null;
}

void _scan(
  String source,
  int start,
  int end,
  Map<String, TagVisualRule> rules,
  int? color,
  int depth,
  List<TagTextRun> out,
) {
  if (start >= end) return;
  if (depth >= maxTagVisualDepth) {
    out.add(TagTextRun(source.substring(start, end), color));
    return;
  }
  var index = start;
  var plainStart = start;
  while (index < end) {
    if (source.codeUnitAt(index) != _lt) {
      index++;
      continue;
    }
    final open = _openMark(source, index, end);
    final rule = open == null ? null : rules[open.name.toLowerCase()];
    final close = open == null || rule == null
        ? null
        : _matchingClose(source, open.end, end, open.name);
    if (open == null || rule == null || close == null) {
      index++;
      continue;
    }
    if (plainStart < index) {
      out.add(TagTextRun(source.substring(plainStart, index), color));
    }
    if (rule.visible) {
      _scan(source, open.end, close.start, rules, rule.color, depth + 1, out);
    }
    index = close.end;
    plainStart = index;
  }
  if (plainStart < end) {
    out.add(TagTextRun(source.substring(plainStart, end), color));
  }
}

List<TagTextRun> _merge(List<TagTextRun> runs) {
  final merged = <TagTextRun>[];
  for (final run in runs) {
    if (run.text.isEmpty) continue;
    if (merged.isNotEmpty && merged.last.color == run.color) {
      final last = merged.removeLast();
      merged.add(TagTextRun(last.text + run.text, run.color));
    } else {
      merged.add(run);
    }
  }
  return merged;
}
