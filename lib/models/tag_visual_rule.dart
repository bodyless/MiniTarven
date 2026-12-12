/// 气泡富文本用的一条标签规则。只影响本地显示，不改消息原文。
class TagVisualRule {
  TagVisualRule({
    required this.id,
    required this.name,
    required this.color,
    this.visible = true,
  });

  static const maxNameLength = 32;

  /// 新规则没选颜色时用的蓝，和气泡默认的暖色正文区分得开。
  static const defaultColor = 0xFFA8C5FF;

  /// 深色气泡上仍然看得清的一组颜色。
  static const palette = <int>[
    0xFFF3E6D4,
    0xFFFFB4A2,
    0xFFFFD166,
    0xFFB7E4C7,
    0xFF8ECAE6,
    defaultColor,
    0xFFD4B4FF,
    0xFFFFB3D9,
    0xFFFF8A80,
    0xFFFFCC80,
    0xFFC5E1A5,
    0xFF80DEEA,
    0xFFFFFFFF,
    0xFFE0E0E0,
    0xFFF48FB1,
    0xFFCE93D8,
  ];

  String id;
  String name;

  /// 不透明 ARGB。
  int color;
  bool visible;

  TagVisualRule copy() =>
      TagVisualRule(id: id, name: name, color: color, visible: visible);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'visible': visible,
  };

  factory TagVisualRule.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? '').toString().trim();
    final color = normalizeTagColor(json['color']);
    final idText = (json['id'] ?? '').toString().trim();
    return TagVisualRule(
      id: idText.isEmpty ? 'tag-$name-$color' : idText,
      name: name,
      color: color,
      visible: json['visible'] is bool ? json['visible'] as bool : true,
    );
  }
}

/// 缺透明度时补成不透明，避免颜色被存成 0xRRGGBB 后变成全透明。
int normalizeTagColor(Object? value) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  if (parsed == null) return TagVisualRule.defaultColor;
  final argb = parsed & 0xFFFFFFFF;
  if ((argb & 0xFF000000) == 0) return argb | 0xFF000000;
  return argb;
}
