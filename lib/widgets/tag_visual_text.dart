import 'package:flutter/material.dart';

import '../logic/tag_visual.dart';
import '../models/tag_visual_rule.dart';

/// 气泡正文。按 [rules] 做富文本，不改 [text] 本身。
class TagVisualText extends StatelessWidget {
  const TagVisualText({
    super.key,
    required this.text,
    required this.rules,
    this.style,
  });

  final String text;
  final List<TagVisualRule> rules;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final runs = renderTagVisual(text, rules);
    if (runs.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final run in runs)
            TextSpan(
              text: run.text,
              style: run.color == null
                  ? null
                  : TextStyle(color: Color(run.color!)),
            ),
        ],
      ),
    );
  }
}
