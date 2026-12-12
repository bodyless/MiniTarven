import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/models/chat_session.dart';
import 'package:mini_tarven/screens/chat_screen.dart';
import 'package:mini_tarven/services/repository.dart';
import 'package:mini_tarven/state/tavern_controller.dart';

void main() {
  testWidgets('世界书在对话上方展开，输入框更紧，纸飞机垂直居中', (tester) async {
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
      lastActivated: const ['神树'],
    );

    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: chat)));
    await tester.pump();

    final loreTop = tester.getTopLeft(find.text('本次世界书 1 条')).dy;
    final messageTop = tester.getTopLeft(find.text('角色说了一句')).dy;
    final fieldTop = tester.getTopLeft(find.byType(TextField)).dy;
    expect(loreTop, lessThan(messageTop));
    expect(loreTop, lessThan(fieldTop));
    expect(tester.getSize(find.byType(ExpansionTile)).height, 42);

    await tester.tap(find.text('本次世界书 1 条'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(find.text('神树')).dy, greaterThan(loreTop));

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.contentPadding, const EdgeInsets.fromLTRB(6, 10, 6, 6));

    final button = tester.getRect(find.byIcon(Icons.send));
    final fieldRect = tester.getRect(find.byType(TextField));
    expect(button.center.dy, closeTo(fieldRect.center.dy, 1));

    final bulb = tester.getRect(find.byIcon(Icons.lightbulb_outline));
    expect(bulb.center.dy, closeTo(button.center.dy, 1));
    expect(bulb.center.dx, greaterThan(button.center.dx));
    expect(tester.getSize(find.byIcon(Icons.send)).width, 18);
    expect(tester.getSize(find.byIcon(Icons.lightbulb_outline)).width, 18);
    expect(bulb.left - button.right, closeTo(10, 1));
  });

  testWidgets('长按和右键都打开同一条消息菜单', (tester) async {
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

    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: controller, chat: chat)));
    await tester.pump();

    await tester.longPress(find.text('角色说了一句'));
    await tester.pumpAndSettle();
    expect(find.text('重新生成'), findsOneWidget);
    expect(find.text('朗读'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('重新生成'), findsNothing);

    await tester.tap(find.text('角色说了一句'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('重新生成'), findsOneWidget);
    expect(find.text('朗读'), findsOneWidget);
  });
}
