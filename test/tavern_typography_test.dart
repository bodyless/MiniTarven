import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/screens/chat_screen.dart';
import 'package:mini_tarven/services/repository.dart';
import 'package:mini_tarven/state/tavern_controller.dart';
import 'package:mini_tarven/theme/tavern_theme.dart';
import 'package:mini_tarven/theme/tavern_typography.dart';

void main() {
  test('主题字号来自同一份配置，气泡不跟正文共用', () {
    final theme = tavernTheme();
    final text = theme.textTheme;
    expect(text.titleLarge?.fontSize, TavernTypography.appBarTitle);
    expect(text.titleMedium?.fontSize, TavernTypography.sectionTitle);
    expect(text.titleSmall?.fontSize, TavernTypography.titleSmall);
    expect(text.headlineSmall?.fontSize, TavernTypography.dialogTitle);
    expect(text.bodyLarge?.fontSize, TavernTypography.bodyLarge);
    expect(text.bodyMedium?.fontSize, TavernTypography.body);
    expect(text.bodySmall?.fontSize, TavernTypography.bodySmall);
    expect(text.labelLarge?.fontSize, TavernTypography.labelLarge);
    expect(text.labelMedium?.fontSize, TavernTypography.labelMedium);
    expect(text.labelSmall?.fontSize, TavernTypography.labelSmall);
    expect(theme.extension<TavernTextStyles>()?.bubble.fontSize, TavernTypography.bubble);
  });

  testWidgets('聊天气泡正文读取配置里的气泡字号', (tester) async {
    final controller = TavernController(Repository(Directory.systemTemp));
    final now = DateTime.utc(2026, 1, 1);
    final chat = ChatSession(
      id: 'chat',
      characterId: 'missing',
      title: '试聊',
      userName: '你',
      messages: [ChatMessage.assistant('m', '角色说了一句')],
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(MaterialApp(
      theme: tavernTheme(),
      home: ChatScreen(controller: controller, chat: chat),
    ));
    await tester.pump();

    final message = tester.widget<Text>(find.text('角色说了一句'));
    expect(message.textSpan?.style?.fontSize, TavernTypography.bubble);
  });
}
