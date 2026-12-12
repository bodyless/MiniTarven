import 'package:flutter/material.dart';

/// 界面基准字号（逻辑像素）。只改这里，不要在各个界面里写 `fontSize`。
///
/// 设置里的小、中、大、特大是整体倍率，会再乘在这些字号上。
/// 气泡正文是单独的 [bubble]，不跟 [body] 共用。
abstract final class TavernTypography {
  /// 聊天气泡正文，以及显示页里那块气泡预览。
  static const bubble = 16.0;

  /// 顶栏标题。对应 `titleLarge`。
  static const appBarTitle = 22.0;

  /// 分区标题，字重比正文粗。对应 `titleMedium`。
  static const sectionTitle = 16.0;

  /// 小标题：提示词来源、颜色、预览。对应 `titleSmall`。
  static const titleSmall = 14.0;

  /// 对话框标题。对应 `headlineSmall`。
  static const dialogTitle = 24.0;

  /// 输入框、列表主标题、空状态。对应 `bodyLarge`。这三处共用一个字号。
  static const bodyLarge = 16.0;

  /// 默认正文、列表副标题、对话框正文、候选页码。对应 `bodyMedium`。
  static const body = 14.0;

  /// 思维链、辅助说明、输入框下方 helper。对应 `bodySmall`。
  static const bodySmall = 12.0;

  /// 按钮、菜单、筛选标签。对应 `labelLarge`。
  static const labelLarge = 14.0;

  /// 说话人名字、头像字母、底栏。对应 `labelMedium`。
  static const labelMedium = 12.0;

  /// 列表尾部，例如聊天列表上的时间。对应 `labelSmall`。
  static const labelSmall = 11.0;

  /// 把基准字号写进 Material 文字样式。颜色、字重和行高仍用 [base]。
  static TextTheme apply(TextTheme base) {
    TextStyle? size(TextStyle? style, double fontSize) => style?.copyWith(fontSize: fontSize);

    return base.copyWith(
      titleLarge: size(base.titleLarge, appBarTitle),
      titleMedium: size(base.titleMedium, sectionTitle),
      titleSmall: size(base.titleSmall, titleSmall),
      headlineSmall: size(base.headlineSmall, dialogTitle),
      bodyLarge: size(base.bodyLarge, bodyLarge),
      bodyMedium: size(base.bodyMedium, body),
      bodySmall: size(base.bodySmall, bodySmall),
      labelLarge: size(base.labelLarge, labelLarge),
      labelMedium: size(base.labelMedium, labelMedium),
      labelSmall: size(base.labelSmall, labelSmall),
    );
  }

  /// 气泡正文。字号来自 [bubble]，其余跟当前正文走。
  static TextStyle bubbleStyle(TextTheme theme) {
    return (theme.bodyMedium ?? const TextStyle()).copyWith(fontSize: bubble);
  }
}

/// 挂在主题上的应用专用文字样式。基准字号仍只在 [TavernTypography]。
class TavernTextStyles extends ThemeExtension<TavernTextStyles> {
  const TavernTextStyles({required this.bubble});

  final TextStyle bubble;

  /// 主题里没有这份扩展时，仍按 [TavernTypography.bubble] 现算，避免漏挂主题就退回框架默认。
  static TavernTextStyles of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<TavernTextStyles>() ??
        TavernTextStyles(bubble: TavernTypography.bubbleStyle(theme.textTheme));
  }

  @override
  TavernTextStyles copyWith({TextStyle? bubble}) {
    return TavernTextStyles(bubble: bubble ?? this.bubble);
  }

  @override
  TavernTextStyles lerp(ThemeExtension<TavernTextStyles>? other, double t) {
    if (other is! TavernTextStyles) return this;
    return TavernTextStyles(bubble: TextStyle.lerp(bubble, other.bubble, t) ?? bubble);
  }
}
